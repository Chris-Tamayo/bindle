#!/usr/bin/env node
import * as cdk from 'aws-cdk-lib';
import { AuthStack, AuthStackProps } from '../lib/auth-stack';
import { DnsStack } from '../lib/dns-stack';
import { JobsStack } from '../lib/jobs-stack';
import { MyBinderStack, SERVICE_TOKEN_PARAMETER } from '../lib/mybinder-stack';
import { DeployRoleStack } from '../lib/deploy-role-stack';

// One account, one region. Nothing here does a context lookup, so `cdk synth`
// runs without AWS credentials (CI synthesizes on every pull request).
const env = { account: '148592180258', region: 'us-east-1' };
const app = new cdk.App();

// Optional: where alarm and budget emails go. CI passes the ALERT_EMAIL repo
// variable as `-c alertEmail=...`, so the address stays out of the repo.
const alertEmail = app.node.tryGetContext('alertEmail') as string | undefined;

// Accounts (Cognito). Flip `sesVerified` and add `providers` in cdk.json's
// mybinderAuthDev once the DKIM records and the provider secrets exist.
// (`-c mybinderAuthDev='{...}'` on the command line arrives as a string.)
const authContext = app.node.tryGetContext('mybinderAuthDev') ?? {};
const authDev = (typeof authContext === 'string' ? JSON.parse(authContext) : authContext) as Pick<
  AuthStackProps,
  'sesVerified' | 'providers' | 'customDomain'
>;
const auth = new AuthStack(app, 'MyBinderAuthDev', {
  env,
  stage: 'dev',
  domainPrefix: 'mybinder-dev',
  emailDomain: 'mybinder.tamago.studio',
  ...authDev,
  description: 'MyBinder accounts (dev): Cognito user pool, email codes, Apple and Google',
});

const apiDomain = 'api.mybinder.tamago.studio';
const api = new MyBinderStack(app, 'MyBinder', {
  env,
  apiDomain,
  userPoolId: auth.userPool.userPoolId,
  alertEmail: alertEmail || undefined,
  description: 'MyBinder API: VPC, Postgres, API server, alarms and budget',
});

const jobs = new JobsStack(app, 'MyBinderJobs', {
  env,
  apiDomain,
  serviceTokenParameter: SERVICE_TOKEN_PARAMETER,
  publicFiles: api.publicFiles,
  alerts: api.alerts,
  description: 'MyBinder catalog jobs: card, price and picture ingest on a schedule',
});
jobs.addStackDependency(api); // the server makes the token the jobs use

new DnsStack(app, 'MyBinderDns', {
  env,
  zoneName: 'mybinder.tamago.studio',
  description: 'MyBinder DNS: everything under mybinder.tamago.studio',
});

// Deployed once by hand (see Backend/aws/README.md); CI deploys the others.
new DeployRoleStack(app, 'MyBinderDeployRole', {
  env,
  repo: 'Chris-Tamayo/bindle',
  ownerId: 67858310,
  repoId: 1488238862,
  existingOidcProviderArn: app.node.tryGetContext('githubOidcProviderArn'),
  description: 'Role GitHub Actions assumes to deploy the MyBinder stack',
});

cdk.Tags.of(app).add('app', 'mybinder');
