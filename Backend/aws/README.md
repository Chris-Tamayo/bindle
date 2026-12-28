# MyBinder on AWS (CDK)

The API backend that replaces Supabase, as a CDK app in TypeScript. Account
`148592180258`, region `us-east-1`.

| Stack | What's in it | Deployed by |
| --- | --- | --- |
| `MyBinder` | VPC (2 AZs, public + isolated subnets, no NAT), RDS Postgres 17 (`db.t4g.micro`, 20 GB gp3, 7-day backups, deletion protection, `pg_cron` preloaded, database `mybinder`), API server (`t4g.nano`, AL2023 arm64, Elastic IP, SSM only, ports 80/443), alarms with EC2 auto-recover, $30 monthly budget | GitHub Actions on merge to main |
| `MyBinderJobs` | The catalog jobs: 4 Lambdas and their EventBridge schedules | GitHub Actions on merge to main |
| `MyBinderDns` | The Route 53 zone for `mybinder.tamago.studio` and its records | GitHub Actions on merge to main |
| `MyBinderDeployRole` | GitHub OIDC provider and the `mybinder-github-deploy` role, which may only assume the CDK bootstrap roles, and only from `main` | Chris, once, by hand |

The server's AMI is resolved from SSM at launch, so a new Amazon Linux release
doesn't replace the server. The database password lives in Secrets Manager
(`mybinder/db/admin`); only the server can read it or reach port 5432.

## Commands

```sh
cd Backend/aws
npm ci
npm test            # assertions on the synthesized templates
npx cdk synth       # no AWS credentials needed
npx cdk diff MyBinder # needs credentials
```

## One-time bootstrap (Chris)

From the repo on the Mac, signed in to the account as an admin
(`aws login`, or `aws configure sso`):

```sh
cd Backend/aws && npm ci
npx cdk bootstrap aws://148592180258/us-east-1
npx cdk deploy MyBinderDeployRole
```

If the account already has a GitHub OIDC provider, the deploy fails on it;
add `-c githubOidcProviderArn=arn:aws:iam::148592180258:oidc-provider/token.actions.githubusercontent.com`.

Then in GitHub, Settings > Secrets and variables > Actions > Variables:

- `AWS_DEPLOY_ROLE_ARN` = the `RoleArn` output
  (`arn:aws:iam::148592180258:role/mybinder-github-deploy`).
- `ALERT_EMAIL` (optional) = where alarms and budget alerts go. AWS sends a
  confirmation email on the first deploy; click it.

Run Actions > AWS > Run workflow on main (or merge any change under
`Backend/aws`). The first deploy takes about 15 minutes, mostly RDS. Then add
the `api` record in `lib/dns-stack.ts`, set to the
`ServerPublicIp` output (shown at the end of the deploy job, and in
CloudFormation > MyBinder > Outputs).

## What runs on the server

`server/setup.sh` installs PostgREST (127.0.0.1:3000) behind Caddy (HTTPS for
`api.mybinder.tamago.studio`), and `server/migrate.sh` applies
`Backend/postgres/platform.sql` and every migration that hasn't run yet
(recorded in `deploy.migrations`). A deploy runs both through SSM whenever
they, the migrations or their settings change, and fails if they do. So
**merging a migration to main applies it to the AWS database**.

- The app's paths stay the same: `/rest/v1/rpc/...`. `/healthz` answers `ok`.
- PostgREST accepts access tokens of the `MyBinderAuthDev` user pool. Its
  signing keys are refreshed daily (`mybinder-jwks.timer`).
- PostgREST's database password is made on the server at each setup and kept
  only in `/etc/mybinder/postgrest.env`.
- Security updates install weekly (`mybinder-updates.timer`).
- Logs: `/var/log/mybinder-setup.log`, `journalctl -u postgrest -u caddy`.

An app build uses it with `SUPABASE_URL = https:/$()/api.mybinder.tamago.studio`,
`SUPABASE_ANON_KEY = mybinder` (any text; the API ignores it) and
`BINDLE_AUTH = cognito`.

`Backend/tests/api_test.py` checks the same setup against a local database
(the `api` job in backend.yml).

## DNS (`MyBinderDns`)

Every record under `mybinder.tamago.studio` is in `lib/dns-stack.ts`, in our own
Route 53 zone. To add or change one, edit that file and merge.

`tamago.studio` itself is Highlights' (its website, email and AWS account).
That zone holds one thing of ours: an NS record that points
`mybinder.tamago.studio` at the four servers in this stack's `NameServers`
output. Never add MyBinder records there, and never delete this zone: a new one
gets new name servers, and MyBinder is offline until that NS record matches.

## Catalog jobs (`MyBinderJobs`)

The functions in `Backend/supabase/functions` run on Lambda from the same
files: `lambda/ingest/index.ts` stands in for the few Deno calls they make.
EventBridge Scheduler runs them at the times pg_cron used on Supabase
(`lib/jobs-stack.ts`). They write through the API with a token that
`server/setup.sh` signs and keeps in SSM (`/mybinder/api/service-token`). Set
pictures go to the `PublicFiles` bucket, which Caddy serves at
`/storage/v1/object/public/set-images/...`.

Run one by hand, or see what the catalog is missing:

```sh
aws lambda invoke --function-name mybinder-ingest-tcgdex --cli-binary-format raw-in-base64-out \
  --cli-read-timeout 660 --payload '{"query":"lang=en&offset=0&limit=3"}' /dev/stdout
aws lambda invoke --function-name mybinder-health /dev/stdout
```

Check that the catalog is complete, by comparing every set and card with
Supabase (read only; `--help` lists what it checks):

```sh
Backend/scripts/verify-catalog.py --pictures 500 --csv ~/Desktop/differences.csv
```

## Free Pro for chosen people

```sh
Backend/scripts/pro-access.py give ash 2027-12-23 "Sent great feedback"   # or: forever
Backend/scripts/pro-access.py end ash "Asked to stop"
Backend/scripts/pro-access.py list                                        # or: show ash
```

By username or sign-in email, after the person has signed in once. The notes
are in `staff.pro_grants`, which the API doesn't serve.

## Shell on the server

```sh
aws ssm start-session --target <ServerInstanceId output>
```

There's no SSH key and port 22 is closed.

## Accounts (`MyBinderAuthDev`)

A Cognito user pool (Essentials) for the app's sign-in: email codes, Sign in
with Apple and Google, all through one public app client (PKCE). Two Lambdas:

- **Pre token generation (V2):** adds `role: authenticated` to both tokens and
  `email` to the access token, which PostgREST and `auth.ensure_user()` read.
- **Pre sign-up:** links a first Apple or Google sign-in to the email user with
  the same verified address (making one if needed), so a person has one `sub`
  however they sign in.

Turned on in steps, in `cdk.json` > `context` > `mybinderAuthDev`:

1. **First deploy** (as is): the pool, the `mybinder-dev` sign-in domain and
   the SES identity for `mybinder.tamago.studio`. The stack outputs three DKIM
   CNAME records: add them to DNS. Email codes stay off until SES verifies
   them (SES console > Identities shows "Verified").
2. **`"sesVerified": true`:** sign-in emails come from
   `signin@mybinder.tamago.studio` and email codes turn on. While the account
   is in the SES sandbox, codes reach only verified addresses; request
   production access in the SES console before launch.
3. **`"providers": ["google", "apple"]`:** once the secrets exist in Secrets
   Manager (us-east-1). Never put them in the repo.
   - `mybinder/auth/google`: `clientId`, `clientSecret` (Google Cloud OAuth
     client, type Web application).
   - `mybinder/auth/apple`: `servicesId`, `teamId`, `keyId`, `privateKey` (the
     .p8 text).
   - Both providers list two redirect URLs:
     `https://auth.mybinder.tamago.studio/oauth2/idpresponse` (the app's) and
     `https://mybinder-dev.auth.us-east-1.amazoncognito.com/oauth2/idpresponse`.
4. **`customDomain`:** `auth.mybinder.tamago.studio`, so Google's and Apple's
   pages show our domain. It uses an ACM certificate (us-east-1) requested by
   hand, and its DNS is a CNAME to the `CustomDomainTarget` output. For
   issuance and renewal, `mybinder.tamago.studio` has its own A records
   (GitHub Pages) and CAA records allowing `amazon.com` and
   `letsencrypt.org`. Don't point it back at GitHub with a CNAME, because
   GitHub's CAA blocks Amazon.

The app picks Cognito with `BINDLE_AUTH = cognito` and the `AppClientId`
output as `COGNITO_CLIENT_ID` (Config/*.xcconfig). With Cognito, Apple opens
Apple's web sign-in in a browser sheet, since a user pool can't take the
native Apple token.
