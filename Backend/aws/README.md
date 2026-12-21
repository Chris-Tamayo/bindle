# Bindle on AWS (CDK)

The API backend that replaces Supabase, as a CDK app in TypeScript. Account
`148592180258`, region `us-east-1`.

| Stack | What's in it | Deployed by |
| --- | --- | --- |
| `Bindle` | VPC (2 AZs, public + isolated subnets, no NAT), RDS Postgres 17 (`db.t4g.micro`, 20 GB gp3, 7-day backups, deletion protection, `pg_cron` preloaded, database `bindle`), API server (`t4g.nano`, AL2023 arm64, Elastic IP, SSM only, ports 80/443), alarms with EC2 auto-recover, $30 monthly budget | GitHub Actions on merge to main |
| `BindleDeployRole` | GitHub OIDC provider and the `bindle-github-deploy` role, which may only assume the CDK bootstrap roles, and only from `main` | Chris, once, by hand |

The server's AMI is resolved from SSM at launch, so a new Amazon Linux release
doesn't replace the server. The database password lives in Secrets Manager
(`bindle/db/admin`); only the server can read it or reach port 5432.

## Commands

```sh
cd Backend/aws
npm ci
npm test            # assertions on the synthesized templates
npx cdk synth       # no AWS credentials needed
npx cdk diff Bindle # needs credentials
```

## One-time bootstrap (Chris)

From the repo on the Mac, signed in to the account as an admin
(`aws login`, or `aws configure sso`):

```sh
cd Backend/aws && npm ci
npx cdk bootstrap aws://148592180258/us-east-1
npx cdk deploy BindleDeployRole
```

If the account already has a GitHub OIDC provider, the deploy fails on it;
add `-c githubOidcProviderArn=arn:aws:iam::148592180258:oidc-provider/token.actions.githubusercontent.com`.

Then in GitHub, Settings > Secrets and variables > Actions > Variables:

- `AWS_DEPLOY_ROLE_ARN` = the `RoleArn` output
  (`arn:aws:iam::148592180258:role/bindle-github-deploy`).
- `ALERT_EMAIL` (optional) = where alarms and budget alerts go. AWS sends a
  confirmation email on the first deploy; click it.

Run Actions > AWS > Run workflow on main (or merge any change under
`Backend/aws`). The first deploy takes about 15 minutes, mostly RDS. Then add
a DNS **A record** for `api.mybinder.tamago.studio` pointing at the
`ServerPublicIp` output (shown at the end of the deploy job, and in
CloudFormation > Bindle > Outputs).

## Shell on the server

```sh
aws ssm start-session --target <ServerInstanceId output>
```

There's no SSH key and port 22 is closed.
