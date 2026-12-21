#!/usr/bin/env node
import * as cdk from 'aws-cdk-lib';
import { AuthStack, AuthStackProps } from '../lib/auth-stack';
import { BindleStack } from '../lib/bindle-stack';
import { DeployRoleStack } from '../lib/deploy-role-stack';

// One account, one region. Nothing here does a context lookup, so `cdk synth`
// runs without AWS credentials (CI synthesizes on every pull request).
const env = { account: '148592180258', region: 'us-east-1' };
const app = new cdk.App();

// Optional: where alarm and budget emails go. CI passes the ALERT_EMAIL repo
// variable as `-c alertEmail=...`, so the address stays out of the repo.
const alertEmail = app.node.tryGetContext('alertEmail') as string | undefined;

new BindleStack(app, 'Bindle', {
  env,
  alertEmail: alertEmail || undefined,
  description: 'Bindle API: VPC, Postgres, API server, alarms and budget',
});

// Accounts (Cognito). Flip `sesVerified` and add `providers` in cdk.json's
// bindleAuthDev once the DKIM records and the provider secrets exist.
// (`-c bindleAuthDev='{...}'` on the command line arrives as a string.)
const authContext = app.node.tryGetContext('bindleAuthDev') ?? {};
const authDev = (typeof authContext === 'string' ? JSON.parse(authContext) : authContext) as Pick<
  AuthStackProps,
  'sesVerified' | 'providers'
>;
new AuthStack(app, 'BindleAuthDev', {
  env,
  stage: 'dev',
  domainPrefix: 'mybinder-dev',
  emailDomain: 'mybinder.tamago.studio',
  ...authDev,
  description: 'Bindle accounts (dev): Cognito user pool, email codes, Apple and Google',
});

// Deployed once by hand (see Backend/aws/README.md); CI only deploys Bindle.
new DeployRoleStack(app, 'BindleDeployRole', {
  env,
  repo: 'Chris-Tamayo/bindle',
  existingOidcProviderArn: app.node.tryGetContext('githubOidcProviderArn'),
  description: 'Role GitHub Actions assumes to deploy the Bindle stack',
});

cdk.Tags.of(app).add('app', 'bindle');
