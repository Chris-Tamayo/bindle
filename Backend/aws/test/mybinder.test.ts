import * as fs from 'node:fs';
import * as path from 'node:path';
import * as cdk from 'aws-cdk-lib';
import { Match, Template } from 'aws-cdk-lib/assertions';
import { MyBinderStack } from '../lib/mybinder-stack';
import { DeployRoleStack } from '../lib/deploy-role-stack';

const env = { account: '148592180258', region: 'us-east-1' };

describe('MyBinder stack', () => {
  const app = new cdk.App();
  const template = Template.fromStack(new MyBinderStack(app, 'MyBinder', {
      env,
      alertEmail: 'ops@example.com',
      apiDomain: 'api.example.com',
      userPoolId: 'us-east-1_TEST',
    }));

  test('VPC has public and isolated subnets over two AZs and no NAT', () => {
    template.resourceCountIs('AWS::EC2::Subnet', 4);
    template.resourceCountIs('AWS::EC2::NatGateway', 0);
  });

  test('Postgres 17 on t4g.micro, 20 GB gp3, 7-day backups, protected', () => {
    template.hasResource('AWS::RDS::DBInstance', {
      Properties: Match.objectLike({
        Engine: 'postgres',
        EngineVersion: '17',
        DBInstanceClass: 'db.t4g.micro',
        AllocatedStorage: '20',
        StorageType: 'gp3',
        StorageEncrypted: true,
        BackupRetentionPeriod: 7,
        DeletionProtection: true,
        PubliclyAccessible: false,
        MultiAZ: false,
      }),
      DeletionPolicy: 'Snapshot',
    });
  });

  test('pg_cron is preloaded', () => {
    template.hasResourceProperties('AWS::RDS::DBParameterGroup', {
      Parameters: { shared_preload_libraries: 'pg_cron', 'cron.database_name': 'mybinder' },
    });
  });

  test('server is a t4g.nano whose AMI is read at launch', () => {
    template.hasResourceProperties('AWS::EC2::Instance', {
      InstanceType: 't4g.nano',
      ImageId: 'resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64',
    });
    // No key pair: shell access is through SSM only.
    const [instance] = Object.values(template.findResources('AWS::EC2::Instance'));
    expect(instance.Properties.KeyName).toBeUndefined();
  });

  test('server role allows SSM sessions', () => {
    template.hasResourceProperties('AWS::IAM::Role', {
      ManagedPolicyArns: Match.arrayWith([
        Match.objectLike({ 'Fn::Join': Match.arrayWith([Match.arrayWith([Match.stringLikeRegexp('AmazonSSMManagedInstanceCore')])]) }),
      ]),
    });
  });

  test('server has a retained Elastic IP', () => {
    template.hasResource('AWS::EC2::EIP', { DeletionPolicy: 'Retain' });
    template.resourceCountIs('AWS::EC2::EIPAssociation', 1);
  });

  test('server is open on 80 and 443 only', () => {
    const groups = template.findResources('AWS::EC2::SecurityGroup', {
      Properties: { GroupDescription: Match.stringLikeRegexp('API server') },
    });
    const [sg] = Object.values(groups);
    const ports = sg.Properties.SecurityGroupIngress.map((r: { FromPort: number }) => r.FromPort).sort();
    expect(ports).toEqual([443, 80]);
  });

  test('database accepts 5432 only from the server', () => {
    const [dbSgId] = Object.keys(template.findResources('AWS::EC2::SecurityGroup', {
      Properties: { GroupDescription: Match.stringLikeRegexp('Db database') },
    }));
    const [serverSgId] = Object.keys(template.findResources('AWS::EC2::SecurityGroup', {
      Properties: { GroupDescription: Match.stringLikeRegexp('API server') },
    }));
    const rules = Object.values(template.findResources('AWS::EC2::SecurityGroupIngress')).filter(
      (r) => r.Properties.GroupId['Fn::GetAtt'][0] === dbSgId,
    );
    expect(rules).toHaveLength(1);
    expect(rules[0].Properties.SourceSecurityGroupId).toEqual({ 'Fn::GetAtt': [serverSgId, 'GroupId'] });
    template.hasResourceProperties('AWS::RDS::DBInstance', { Port: '5432' });
  });

  test('the server is set up through SSM, and the deploy waits for it', () => {
    const [setup] = Object.values(template.findResources('AWS::SSM::Association'));
    expect(setup.Properties.WaitForSuccessTimeoutSeconds).toBeGreaterThan(0);
    const commands = JSON.stringify(setup.Properties.Parameters.commands);
    expect(commands).toContain('API_DOMAIN=api.example.com');
    expect(commands).toContain('USER_POOL_ID=us-east-1_TEST');
    // It needs the role's permissions (the files and the password) and the database.
    const kinds = setup.DependsOn.map((id: string) => template.toJSON().Resources[id].Type);
    expect(kinds).toEqual(expect.arrayContaining(['AWS::IAM::Policy', 'AWS::RDS::DBInstance']));
  });

  test('the setup files hold the scripts and migrations, nothing else', () => {
    const out = app.synth().directory;
    const dir = fs
      .readdirSync(out)
      .map((name) => path.join(out, name))
      .find((entry) => fs.existsSync(path.join(entry, 'postgres')))!;
    expect(fs.readdirSync(dir).sort()).toEqual(['aws', 'postgres', 'supabase']);
    expect(fs.readdirSync(path.join(dir, 'aws'))).toEqual(['server']);
    expect(fs.readdirSync(path.join(dir, 'supabase'))).toEqual(['migrations']);
    expect(fs.existsSync(path.join(dir, 'aws/server/systemd/postgrest.service'))).toBe(true);
  });

  test('host failure recovers the instance', () => {
    template.hasResourceProperties('AWS::CloudWatch::Alarm', {
      MetricName: 'StatusCheckFailed_System',
      AlarmActions: Match.arrayWith([{ 'Fn::Join': ['', Match.arrayWith([':automate:us-east-1:ec2:recover'])] }]),
    });
  });

  test('every alarm notifies the alerts topic', () => {
    const alarms = Object.values(template.findResources('AWS::CloudWatch::Alarm'));
    expect(alarms.length).toBeGreaterThanOrEqual(6);
    for (const alarm of alarms) {
      expect(alarm.Properties.AlarmActions).toContainEqual({ Ref: expect.stringMatching(/^Alerts/) });
    }
  });

  test('$30 monthly budget alerts the topic, which budgets may publish to', () => {
    template.hasResourceProperties('AWS::Budgets::Budget', {
      Budget: Match.objectLike({ BudgetLimit: { Amount: 30, Unit: 'USD' }, TimeUnit: 'MONTHLY' }),
    });
    template.hasResourceProperties('AWS::SNS::TopicPolicy', {
      PolicyDocument: Match.objectLike({
        Statement: Match.arrayWith([Match.objectLike({ Principal: { Service: 'budgets.amazonaws.com' } })]),
      }),
    });
    template.hasResourceProperties('AWS::SNS::Subscription', { Protocol: 'email' });
  });
});

describe('Deploy role stack', () => {
  test('only main of the repo can assume it, and it can only assume CDK roles', () => {
    const app = new cdk.App();
    const template = Template.fromStack(
      new DeployRoleStack(app, 'Role', { env, repo: 'Chris-Tamayo/bindle', ownerId: 67858310, repoId: 1488238862 }),
    );
    template.resourceCountIs('AWS::IAM::OIDCProvider', 1);
    template.hasResourceProperties('AWS::IAM::Role', {
      AssumeRolePolicyDocument: {
        Statement: [
          Match.objectLike({
            Condition: {
              StringEquals: {
                'token.actions.githubusercontent.com:aud': 'sts.amazonaws.com',
                'token.actions.githubusercontent.com:sub': [
                  'repo:Chris-Tamayo/bindle:ref:refs/heads/main',
                  'repo:Chris-Tamayo@67858310/bindle@1488238862:ref:refs/heads/main',
                ],
              },
            },
          }),
        ],
      },
    });
    template.hasResourceProperties('AWS::IAM::Policy', {
      PolicyDocument: {
        Statement: [
          Match.objectLike({
            Action: ['sts:AssumeRole', 'sts:TagSession'],
            Resource: 'arn:aws:iam::148592180258:role/cdk-*-148592180258-us-east-1',
          }),
        ],
      },
    });
  });

  test('reuses an existing OIDC provider when given one', () => {
    const app = new cdk.App();
    const template = Template.fromStack(
      new DeployRoleStack(app, 'Role', {
        env,
        repo: 'Chris-Tamayo/bindle',
        ownerId: 67858310,
        repoId: 1488238862,
        existingOidcProviderArn: 'arn:aws:iam::148592180258:oidc-provider/token.actions.githubusercontent.com',
      }),
    );
    template.resourceCountIs('AWS::IAM::OIDCProvider', 0);
  });
});
