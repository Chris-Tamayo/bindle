import * as cdk from 'aws-cdk-lib';
import { Match, Template } from 'aws-cdk-lib/assertions';
import { AuthStack, AuthStackProps } from '../lib/auth-stack';

const preToken = require('../lambda/pre-token/index.js');
const linkAccounts = require('../lambda/link-accounts/index.js');

const env = { account: '148592180258', region: 'us-east-1' };

function synth(extra: Partial<AuthStackProps> = {}): Template {
  const app = new cdk.App();
  return Template.fromStack(
    new AuthStack(app, 'MyBinderAuthDev', {
      env,
      stage: 'dev',
      domainPrefix: 'mybinder-dev',
      emailDomain: 'mybinder.tamago.studio',
      ...extra,
    }),
  );
}

describe('Auth stack', () => {
  const template = synth();

  test('Essentials pool, email as username, kept if the stack goes', () => {
    template.hasResource('AWS::Cognito::UserPool', {
      Properties: Match.objectLike({
        UserPoolTier: 'ESSENTIALS',
        UsernameAttributes: ['email'],
        DeletionProtection: 'ACTIVE',
      }),
      DeletionPolicy: 'Retain',
    });
  });

  test('pre-token trigger is V2 and pre sign-up links accounts', () => {
    template.hasResourceProperties('AWS::Cognito::UserPool', {
      LambdaConfig: {
        PreTokenGenerationConfig: { LambdaVersion: 'V2_0', LambdaArn: Match.anyValue() },
        PreSignUp: Match.anyValue(),
      },
    });
  });

  test('app client is public, PKCE code flow back to the app, USER_AUTH for email codes', () => {
    template.hasResourceProperties('AWS::Cognito::UserPoolClient', {
      GenerateSecret: false,
      AllowedOAuthFlows: ['code'],
      AllowedOAuthFlowsUserPoolClient: true,
      CallbackURLs: ['bindle://auth-callback'],
      ExplicitAuthFlows: Match.arrayWith(['ALLOW_USER_AUTH', 'ALLOW_REFRESH_TOKEN_AUTH']),
      PreventUserExistenceErrors: 'ENABLED',
      SupportedIdentityProviders: ['COGNITO'],
    });
    template.hasResourceProperties('AWS::Cognito::UserPoolDomain', { Domain: 'mybinder-dev' });
  });

  test('until SES is verified: Cognito email, no email codes, no social providers', () => {
    template.hasResourceProperties('AWS::Cognito::UserPool', {
      EmailConfiguration: { EmailSendingAccount: 'COGNITO_DEFAULT' },
      Policies: { SignInPolicy: { AllowedFirstAuthFactors: ['PASSWORD'] } },
    });
    template.resourceCountIs('AWS::Cognito::UserPoolIdentityProvider', 0);
    template.hasResourceProperties('AWS::SES::EmailIdentity', { EmailIdentity: 'mybinder.tamago.studio' });
  });

  test('fully on: SES sender, email codes, Apple and Google from Secrets Manager', () => {
    const on = synth({ sesVerified: true, providers: ['apple', 'google'] });
    on.hasResourceProperties('AWS::Cognito::UserPool', {
      EmailConfiguration: Match.objectLike({
        EmailSendingAccount: 'DEVELOPER',
        From: 'MyBinder <signin@mybinder.tamago.studio>',
      }),
      Policies: { SignInPolicy: { AllowedFirstAuthFactors: ['PASSWORD', 'EMAIL_OTP'] } },
    });
    on.hasResourceProperties('AWS::Cognito::UserPoolIdentityProvider', {
      ProviderName: 'Google',
      ProviderDetails: Match.objectLike({
        client_secret: '{{resolve:secretsmanager:mybinder/auth/google:SecretString:clientSecret::}}',
      }),
    });
    on.hasResourceProperties('AWS::Cognito::UserPoolIdentityProvider', {
      ProviderName: 'SignInWithApple',
      ProviderDetails: Match.objectLike({
        private_key: '{{resolve:secretsmanager:mybinder/auth/apple:SecretString:privateKey::}}',
      }),
    });
    on.hasResourceProperties('AWS::Cognito::UserPoolClient', {
      SupportedIdentityProviders: ['COGNITO', 'SignInWithApple', 'Google'],
    });
  });
});

test('custom sign-in domain sits beside the prefix domain', () => {
  const custom = synth({
    customDomain: { name: 'auth.mybinder.tamago.studio', certificateArn: 'arn:aws:acm:us-east-1:148592180258:certificate/x' },
  });
  custom.resourceCountIs('AWS::Cognito::UserPoolDomain', 2);
  custom.hasResourceProperties('AWS::Cognito::UserPoolDomain', {
    Domain: 'auth.mybinder.tamago.studio',
    CustomDomainConfig: { CertificateArn: 'arn:aws:acm:us-east-1:148592180258:certificate/x' },
  });
  custom.hasResourceProperties('AWS::Cognito::UserPoolDomain', { Domain: 'mybinder-dev' });
});

describe('pre-token Lambda', () => {
  test('adds role to both tokens and email to the access token', async () => {
    const event = await preToken.handler({ request: { userAttributes: { email: 'a@b.co' } } });
    const details = event.response.claimsAndScopeOverrideDetails;
    expect(details.idTokenGeneration.claimsToAddOrOverride).toEqual({ role: 'authenticated' });
    expect(details.accessTokenGeneration.claimsToAddOrOverride).toEqual({ role: 'authenticated', email: 'a@b.co' });
  });
});

describe('link-accounts Lambda', () => {
  type Call = [string, Record<string, unknown>];
  function fakeClient(users: Array<{ Username: string; UserStatus: string }>) {
    const calls: Call[] = [];
    return {
      calls,
      send: async (name: string, input: Record<string, unknown>) => {
        calls.push([name, input]);
        if (name === 'ListUsers') return { Users: users };
        if (name === 'AdminCreateUser') return { User: { Username: 'new-uuid' } };
        return {};
      },
    };
  }
  const google = (attrs: Record<string, string> = { email: 'Ash@Example.com', email_verified: 'true' }) => ({
    triggerSource: 'PreSignUp_ExternalProvider',
    userPoolId: 'us-east-1_X',
    userName: 'Google_1234',
    request: { userAttributes: attrs },
  });

  test('links to the existing email user', async () => {
    const client = fakeClient([{ Username: 'old-uuid', UserStatus: 'CONFIRMED' }]);
    await linkAccounts.makeHandler(client)(google());
    expect(client.calls.map((c) => c[0])).toEqual(['ListUsers', 'AdminLinkProviderForUser']);
    expect(client.calls[0][1].Filter).toBe('email = "ash@example.com"');
    expect(client.calls[1][1]).toMatchObject({
      DestinationUser: { ProviderName: 'Cognito', ProviderAttributeValue: 'old-uuid' },
      SourceUser: { ProviderName: 'Google', ProviderAttributeName: 'Cognito_Subject', ProviderAttributeValue: '1234' },
    });
  });

  test('makes a confirmed email user first when there is none', async () => {
    const client = fakeClient([{ Username: 'Google_999', UserStatus: 'EXTERNAL_PROVIDER' }]);
    await linkAccounts.makeHandler(client)({ ...google(), userName: 'SignInWithApple_000.abc' });
    expect(client.calls.map((c) => c[0])).toEqual([
      'ListUsers',
      'AdminCreateUser',
      'AdminSetUserPassword',
      'AdminLinkProviderForUser',
    ]);
    expect(client.calls[2][1]).toMatchObject({ Username: 'new-uuid', Permanent: true });
    expect(client.calls[3][1]).toMatchObject({
      DestinationUser: { ProviderAttributeValue: 'new-uuid' },
      SourceUser: { ProviderName: 'SignInWithApple', ProviderAttributeValue: '000.abc' },
    });
  });

  test('leaves unverified emails and email sign-ups alone', async () => {
    const client = fakeClient([]);
    await linkAccounts.makeHandler(client)(google({ email: 'a@b.co', email_verified: 'false' }));
    await linkAccounts.makeHandler(client)({ ...google(), triggerSource: 'PreSignUp_SignUp' });
    expect(client.calls).toEqual([]);
  });
});
