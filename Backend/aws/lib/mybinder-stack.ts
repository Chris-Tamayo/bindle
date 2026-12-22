import * as path from 'node:path';
import * as cdk from 'aws-cdk-lib';
import * as budgets from 'aws-cdk-lib/aws-budgets';
import * as cloudwatch from 'aws-cdk-lib/aws-cloudwatch';
import * as cwActions from 'aws-cdk-lib/aws-cloudwatch-actions';
import * as ec2 from 'aws-cdk-lib/aws-ec2';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as rds from 'aws-cdk-lib/aws-rds';
import * as s3 from 'aws-cdk-lib/aws-s3';
import * as assets from 'aws-cdk-lib/aws-s3-assets';
import * as sns from 'aws-cdk-lib/aws-sns';
import * as subs from 'aws-cdk-lib/aws-sns-subscriptions';
import * as ssm from 'aws-cdk-lib/aws-ssm';
import { Construct } from 'constructs';

export interface MyBinderStackProps extends cdk.StackProps {
  /** Email subscribed to alarms and budget alerts. Unset: the topic has no subscriber. */
  readonly alertEmail?: string;
  /** Monthly cost budget in USD. */
  readonly monthlyBudgetUsd?: number;
  /** Where the API answers. Its DNS A record points at the server's fixed IP. */
  readonly apiDomain: string;
  /** The Cognito pool whose access tokens the API accepts. */
  readonly userPoolId: string;
}

/** AL2023 arm64, read when the instance launches, so a new AMI doesn't replace the server. */
const AL2023_ARM64 = '/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64';

export const DATABASE_NAME = 'mybinder';

/** Where the server keeps the token the catalog jobs write with. */
export const SERVICE_TOKEN_PARAMETER = '/mybinder/api/service-token';

/**
 * The whole API backend: a VPC with no NAT, one small server with a fixed IP
 * (api.mybinder.tamago.studio points at it), Postgres reachable only from that
 * server, alarms and a cost budget.
 */
export class MyBinderStack extends cdk.Stack {
  public readonly vpc: ec2.Vpc;
  public readonly server: ec2.Instance;
  public readonly database: rds.DatabaseInstance;
  public readonly alerts: sns.Topic;
  /** Public pictures, served by the API at /storage/v1/object/public/. */
  public readonly publicFiles: s3.Bucket;

  constructor(scope: Construct, id: string, props: MyBinderStackProps) {
    super(scope, id, props);

    // Network: public subnets for the server, isolated ones for the database.
    // No NAT gateway (about $32/month); the server reaches out through its own
    // public IP, and the database needs no internet.
    // The AZ list is cached in cdk.context.json, so synth needs no AWS credentials.
    this.vpc = new ec2.Vpc(this, 'Vpc', {
      maxAzs: 2,
      natGateways: 0,
      subnetConfiguration: [
        { name: 'public', subnetType: ec2.SubnetType.PUBLIC, cidrMask: 24 },
        { name: 'db', subnetType: ec2.SubnetType.PRIVATE_ISOLATED, cidrMask: 24 },
      ],
    });

    // API server.
    const serverSg = new ec2.SecurityGroup(this, 'ServerSg', {
      vpc: this.vpc,
      description: 'MyBinder API server: HTTP and HTTPS from anywhere, no SSH',
    });
    serverSg.addIngressRule(ec2.Peer.anyIpv4(), ec2.Port.tcp(80), 'HTTP (ACME and redirect)');
    serverSg.addIngressRule(ec2.Peer.anyIpv4(), ec2.Port.tcp(443), 'HTTPS');

    this.server = new ec2.Instance(this, 'Server', {
      vpc: this.vpc,
      vpcSubnets: { subnetType: ec2.SubnetType.PUBLIC },
      instanceType: ec2.InstanceType.of(ec2.InstanceClass.T4G, ec2.InstanceSize.NANO),
      machineImage: ec2.MachineImage.resolveSsmParameterAtLaunch(AL2023_ARM64, {
        os: ec2.OperatingSystemType.LINUX,
      }),
      securityGroup: serverSg,
      ssmSessionPermissions: true, // shell access through SSM Session Manager only
      requireImdsv2: true,
      blockDevices: [
        {
          deviceName: '/dev/xvda',
          volume: ec2.BlockDeviceVolume.ebs(8, {
            volumeType: ec2.EbsDeviceVolumeType.GP3,
            encrypted: true,
          }),
        },
      ],
    });

    // Fixed public IP for the DNS A record. Kept if the stack is ever torn
    // down, so the record doesn't silently point at someone else's server.
    const eip = new ec2.CfnEIP(this, 'ServerIp', { tags: [{ key: 'Name', value: 'mybinder-api' }] });
    eip.applyRemovalPolicy(cdk.RemovalPolicy.RETAIN);
    new ec2.CfnEIPAssociation(this, 'ServerIpAssociation', {
      allocationId: eip.attrAllocationId,
      instanceId: this.server.instanceId,
    });

    // Database: Postgres 17 with pg_cron, in the isolated subnets.
    const parameterGroup = new rds.ParameterGroup(this, 'DbParams', {
      engine: rds.DatabaseInstanceEngine.postgres({ version: rds.PostgresEngineVersion.VER_17 }),
      description: 'MyBinder Postgres 17 with pg_cron',
      parameters: {
        shared_preload_libraries: 'pg_cron',
        'cron.database_name': DATABASE_NAME,
      },
    });

    this.database = new rds.DatabaseInstance(this, 'Db', {
      engine: rds.DatabaseInstanceEngine.postgres({ version: rds.PostgresEngineVersion.VER_17 }),
      instanceType: ec2.InstanceType.of(ec2.InstanceClass.T4G, ec2.InstanceSize.MICRO),
      vpc: this.vpc,
      vpcSubnets: { subnetType: ec2.SubnetType.PRIVATE_ISOLATED },
      multiAz: false,
      publiclyAccessible: false,
      databaseName: DATABASE_NAME,
      port: 5432,
      credentials: rds.Credentials.fromGeneratedSecret('mybinder_admin', {
        secretName: 'mybinder/db/admin',
      }),
      parameterGroup,
      allocatedStorage: 20,
      maxAllocatedStorage: 50,
      storageType: rds.StorageType.GP3,
      storageEncrypted: true,
      backupRetention: cdk.Duration.days(7),
      preferredBackupWindow: '08:00-08:30', // after midnight Pacific
      preferredMaintenanceWindow: 'sun:09:00-sun:09:30',
      autoMinorVersionUpgrade: true,
      deletionProtection: true,
      removalPolicy: cdk.RemovalPolicy.SNAPSHOT,
    });

    // Only the API server can reach Postgres, and it can read the password.
    this.database.connections.allowDefaultPortFrom(this.server, 'API server');
    this.database.secret!.grantRead(this.server);

    this.publicFiles = new s3.Bucket(this, 'PublicFiles', {
      publicReadAccess: true,
      blockPublicAccess: new s3.BlockPublicAccess({
        blockPublicAcls: true, ignorePublicAcls: true, blockPublicPolicy: false, restrictPublicBuckets: false,
      }),
      enforceSSL: true,
      removalPolicy: cdk.RemovalPolicy.RETAIN,
    });

    this.setUpServer(props);

    // Alerts: alarms and the budget publish to one topic.
    this.alerts = new sns.Topic(this, 'Alerts', { displayName: 'MyBinder alerts' });
    if (props.alertEmail) {
      this.alerts.addSubscription(new subs.EmailSubscription(props.alertEmail));
    }
    this.alerts.addToResourcePolicy(
      new iam.PolicyStatement({
        actions: ['sns:Publish'],
        principals: [new iam.ServicePrincipal('budgets.amazonaws.com')],
        resources: [this.alerts.topicArn],
        conditions: { StringEquals: { 'aws:SourceAccount': this.account } },
      }),
    );
    this.addAlarms();

    new budgets.CfnBudget(this, 'Budget', {
      budget: {
        budgetName: 'mybinder-monthly',
        budgetType: 'COST',
        timeUnit: 'MONTHLY',
        budgetLimit: { amount: props.monthlyBudgetUsd ?? 30, unit: 'USD' },
      },
      notificationsWithSubscribers: [
        { threshold: 80, notificationType: 'ACTUAL' },
        { threshold: 100, notificationType: 'FORECASTED' },
      ].map(({ threshold, notificationType }) => ({
        notification: {
          notificationType,
          comparisonOperator: 'GREATER_THAN',
          threshold,
          thresholdType: 'PERCENTAGE',
        },
        subscribers: [{ subscriptionType: 'SNS', address: this.alerts.topicArn }],
      })),
    });

    new cdk.CfnOutput(this, 'ServerPublicIp', {
      value: eip.attrPublicIp,
      description: 'A record for api.mybinder.tamago.studio',
    });
    new cdk.CfnOutput(this, 'ServerInstanceId', {
      value: this.server.instanceId,
      description: 'aws ssm start-session --target <this>',
    });
    new cdk.CfnOutput(this, 'DbEndpoint', { value: this.database.dbInstanceEndpointAddress });
    new cdk.CfnOutput(this, 'DbSecretArn', { value: this.database.secret!.secretArn });
  }

  /**
   * PostgREST, Caddy and the database schema, installed by server/setup.sh.
   * State Manager runs it on the server when the instance is new and whenever
   * the scripts, migrations or settings change (they're in the parameters), and
   * the deploy waits for it: a failed setup rolls the stack back.
   */
  private setUpServer(props: MyBinderStackProps): void {
    const files = new assets.Asset(this, 'ServerFiles', {
      path: path.join(__dirname, '..', '..'), // Backend/
      exclude: ['/*', '!/aws', '/aws/*', '!/aws/server', '!/postgres', '!/supabase', '/supabase/*', '!/supabase/migrations'],
      ignoreMode: cdk.IgnoreMode.GIT,
    });
    files.grantRead(this.server);
    this.server.addToRolePolicy(
      new iam.PolicyStatement({
        actions: ['ssm:PutParameter'],
        resources: [this.formatArn({ service: 'ssm', resource: 'parameter', resourceName: SERVICE_TOKEN_PARAMETER.slice(1) })],
      }),
    );

    const setup = new ssm.CfnAssociation(this, 'ServerSetup', {
      name: 'AWS-RunShellScript',
      associationName: 'mybinder-server-setup',
      targets: [{ key: 'InstanceIds', values: [this.server.instanceId] }],
      parameters: {
        commands: [
          'set -eu',
          'dir=$(mktemp -d)',
          `trap 'rm -rf "$dir"' EXIT`,
          `aws s3 cp --only-show-errors ${files.s3ObjectUrl} "$dir/files.zip"`,
          'python3 -m zipfile -e "$dir/files.zip" "$dir/backend"',
          `export AWS_REGION=${this.region} API_DOMAIN=${props.apiDomain} USER_POOL_ID=${props.userPoolId} DB_SECRET_ARN=${this.database.secret!.secretArn} SERVICE_TOKEN_PARAMETER=${SERVICE_TOKEN_PARAMETER} PUBLIC_FILES_HOST=${this.publicFiles.bucketRegionalDomainName}`,
          'bash "$dir/backend/aws/server/setup.sh" >/var/log/mybinder-setup.log 2>&1 || { tail -c 2000 /var/log/mybinder-setup.log; exit 1; }',
          'tail -n 5 /var/log/mybinder-setup.log',
        ],
        executionTimeout: ['1200'],
      },
      waitForSuccessTimeoutSeconds: 1500,
    });
    // The server must be allowed to read the files and the password first.
    setup.node.addDependency(this.server, this.database);
  }

  private addAlarms(): void {
    const notify = new cwActions.SnsAction(this.alerts);
    const ec2Metric = (metricName: string, statistic = 'Maximum') =>
      new cloudwatch.Metric({
        namespace: 'AWS/EC2',
        metricName,
        dimensionsMap: { InstanceId: this.server.instanceId },
        statistic,
        period: cdk.Duration.minutes(1),
      });

    // A host problem: move the instance to healthy hardware (same IP, same disk).
    const hostFailed = ec2Metric('StatusCheckFailed_System').createAlarm(this, 'ServerHostFailed', {
      alarmDescription: 'EC2 system status check failed; recovering the instance',
      threshold: 1,
      evaluationPeriods: 2,
      comparisonOperator: cloudwatch.ComparisonOperator.GREATER_THAN_OR_EQUAL_TO_THRESHOLD,
    });
    hostFailed.addAlarmAction(new cwActions.Ec2Action(cwActions.Ec2InstanceAction.RECOVER), notify);

    // The OS stopped answering: reboot it.
    const osFailed = ec2Metric('StatusCheckFailed_Instance').createAlarm(this, 'ServerOsFailed', {
      alarmDescription: 'EC2 instance status check failed; rebooting',
      threshold: 1,
      evaluationPeriods: 3,
      comparisonOperator: cloudwatch.ComparisonOperator.GREATER_THAN_OR_EQUAL_TO_THRESHOLD,
    });
    osFailed.addAlarmAction(new cwActions.Ec2Action(cwActions.Ec2InstanceAction.REBOOT), notify);

    const alarms: cloudwatch.Alarm[] = [
      new cloudwatch.Alarm(this, 'ServerCpuHigh', {
        alarmDescription: 'API server CPU above 80% for 15 minutes',
        metric: ec2Metric('CPUUtilization', 'Average').with({ period: cdk.Duration.minutes(5) }),
        threshold: 80,
        evaluationPeriods: 3,
      }),
      new cloudwatch.Alarm(this, 'DbCpuHigh', {
        alarmDescription: 'Database CPU above 80% for 15 minutes',
        metric: this.database.metricCPUUtilization({ period: cdk.Duration.minutes(5) }),
        threshold: 80,
        evaluationPeriods: 3,
      }),
      new cloudwatch.Alarm(this, 'DbStorageLow', {
        alarmDescription: 'Database free storage below 2 GiB',
        metric: this.database.metricFreeStorageSpace({ period: cdk.Duration.minutes(5) }),
        threshold: 2 * 1024 ** 3,
        evaluationPeriods: 1,
        comparisonOperator: cloudwatch.ComparisonOperator.LESS_THAN_THRESHOLD,
      }),
      new cloudwatch.Alarm(this, 'DbMemoryLow', {
        alarmDescription: 'Database freeable memory below 64 MiB for 15 minutes',
        metric: this.database.metricFreeableMemory({ period: cdk.Duration.minutes(5) }),
        threshold: 64 * 1024 ** 2,
        evaluationPeriods: 3,
        comparisonOperator: cloudwatch.ComparisonOperator.LESS_THAN_THRESHOLD,
      }),
    ];
    for (const alarm of alarms) alarm.addAlarmAction(notify);
  }
}
