import * as cdk from 'aws-cdk-lib';
import * as iam from 'aws-cdk-lib/aws-iam';
import { Construct } from 'constructs';

export interface DeployRoleStackProps extends cdk.StackProps {
  /** owner/name exactly as GitHub reports it; the OIDC `sub` claim is case-sensitive. */
  readonly repo: string;
  /**
   * GitHub's numeric owner and repository ids. This repo's tokens carry the
   * immutable subject form, repo:owner@<ownerId>/name@<repoId>:ref:..., so
   * the role accepts that as well as the plain owner/name form.
   */
  readonly ownerId: number;
  readonly repoId: number;
  /** Reuse a GitHub OIDC provider the account already has (an account can have only one). */
  readonly existingOidcProviderArn?: string;
}

/**
 * The role `.github/workflows/aws.yml` assumes on pushes to main. It can do
 * nothing itself except assume the CDK bootstrap roles, which do the deploy.
 */
export class DeployRoleStack extends cdk.Stack {
  public readonly role: iam.Role;

  constructor(scope: Construct, id: string, props: DeployRoleStackProps) {
    super(scope, id, props);

    const providerArn =
      props.existingOidcProviderArn ??
      new iam.CfnOIDCProvider(this, 'GitHubOidc', {
        url: 'https://token.actions.githubusercontent.com',
        clientIdList: ['sts.amazonaws.com'],
      }).attrArn;

    const [owner, name] = props.repo.split('/');
    this.role = new iam.Role(this, 'Role', {
      roleName: 'mybinder-github-deploy',
      maxSessionDuration: cdk.Duration.hours(1),
      assumedBy: new iam.WebIdentityPrincipal(providerArn, {
        StringEquals: {
          'token.actions.githubusercontent.com:aud': 'sts.amazonaws.com',
          'token.actions.githubusercontent.com:sub': [
            `repo:${props.repo}:ref:refs/heads/main`,
            `repo:${owner}@${props.ownerId}/${name}@${props.repoId}:ref:refs/heads/main`,
          ],
        },
      }),
    });

    this.role.addToPolicy(
      new iam.PolicyStatement({
        actions: ['sts:AssumeRole', 'sts:TagSession'],
        resources: [`arn:aws:iam::${this.account}:role/cdk-*-${this.account}-${this.region}`],
      }),
    );

    new cdk.CfnOutput(this, 'RoleArn', {
      value: this.role.roleArn,
      description: 'Set as the AWS_DEPLOY_ROLE_ARN repository variable',
    });
  }
}
