import * as path from 'node:path';
import * as cdk from 'aws-cdk-lib';
import * as acm from 'aws-cdk-lib/aws-certificatemanager';
import * as cognito from 'aws-cdk-lib/aws-cognito';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as lambda from 'aws-cdk-lib/aws-lambda';
import * as logs from 'aws-cdk-lib/aws-logs';
import * as ses from 'aws-cdk-lib/aws-ses';
import { Construct } from 'constructs';

export type SocialProvider = 'apple' | 'google';

export interface AuthStackProps extends cdk.StackProps {
  /** dev or prod: names the pool and its sign-in domain. */
  readonly stage: string;
  /** Prefix of the Cognito sign-in domain: <prefix>.auth.us-east-1.amazoncognito.com. */
  readonly domainPrefix: string;
  /** Domain the sign-in emails come from. Its SES identity is made here. */
  readonly emailDomain: string;
  /**
   * The SES identity for `emailDomain` is verified (its DKIM records are in
   * DNS). Until then the pool can't send through SES, so email codes are off.
   */
  readonly sesVerified?: boolean;
  /**
   * Social sign-in to turn on. Each needs its secret in Secrets Manager first:
   * mybinder/auth/google {clientId, clientSecret} and
   * mybinder/auth/apple {servicesId, teamId, keyId, privateKey}.
   */
  readonly providers?: SocialProvider[];
  /**
   * Our own sign-in domain (auth.mybinder.tamago.studio), shown on Google's
   * and Apple's pages instead of amazoncognito.com. The ACM certificate
   * (us-east-1) must be issued first. The prefix domain keeps working.
   */
  readonly customDomain?: { readonly name: string; readonly certificateArn: string };
}

/** Where the app gets the OAuth redirect back (App: AuthService.oauthRedirect). */
export const APP_CALLBACK = 'bindle://auth-callback';
export const APP_SIGNED_OUT = 'bindle://signed-out';

/**
 * Accounts: a Cognito user pool (Essentials) with email codes, Sign in with
 * Apple and Google. The token's `sub` is the user id the database uses, and
 * a pre-token Lambda adds `role: authenticated` for PostgREST.
 */
export class AuthStack extends cdk.Stack {
  public readonly userPool: cognito.UserPool;
  public readonly client: cognito.UserPoolClient;

  constructor(scope: Construct, id: string, props: AuthStackProps) {
    super(scope, id, props);
    const providers = props.providers ?? [];

    // Sign-in emails need our own SES identity (Cognito's built-in sender
    // can't send email codes). DKIM records to add are in the outputs.
    const identity = new ses.EmailIdentity(this, 'EmailIdentity', {
      identity: ses.Identity.domain(props.emailDomain),
    });
    identity.dkimRecords.forEach((record, i) =>
      new cdk.CfnOutput(this, `DkimRecord${i + 1}`, {
        value: `CNAME ${record.name} -> ${record.value}`,
        description: 'Add to DNS to verify the sign-in email domain',
      }),
    );

    this.userPool = new cognito.UserPool(this, 'Users', {
      userPoolName: `mybinder-${props.stage}`,
      featurePlan: cognito.FeaturePlan.ESSENTIALS,
      selfSignUpEnabled: true,
      signInAliases: { email: true },
      signInCaseSensitive: false,
      autoVerify: { email: true },
      keepOriginal: { email: true },
      standardAttributes: { email: { required: true, mutable: true } },
      signInPolicy: { allowedFirstAuthFactors: { password: true, emailOtp: props.sesVerified ?? false } },
      accountRecovery: cognito.AccountRecovery.EMAIL_ONLY,
      email: props.sesVerified
        ? cognito.UserPoolEmail.withSES({
            fromEmail: `signin@${props.emailDomain}`,
            fromName: 'MyBinder',
            sesVerifiedDomain: props.emailDomain,
            sesRegion: this.region,
          })
        : cognito.UserPoolEmail.withCognito(),
      userVerification: {
        emailSubject: 'Your MyBinder code',
        emailBody: 'Your MyBinder sign-in code is {####}',
        emailStyle: cognito.VerificationEmailStyle.CODE,
      },
      deletionProtection: true,
      removalPolicy: cdk.RemovalPolicy.RETAIN,
    });

    // role (and email) claims for PostgREST and auth.ensure_user().
    const preToken = this.handler('PreToken', 'pre-token');
    this.userPool.addTrigger(
      cognito.UserPoolOperation.PRE_TOKEN_GENERATION_CONFIG,
      preToken,
      cognito.LambdaVersion.V2_0,
    );

    // Apple and Google sign-ins join the email account with the same address.
    const link = this.handler('LinkAccounts', 'link-accounts');
    link.addToRolePolicy(
      new iam.PolicyStatement({
        actions: [
          'cognito-idp:ListUsers',
          'cognito-idp:AdminCreateUser',
          'cognito-idp:AdminSetUserPassword',
          'cognito-idp:AdminLinkProviderForUser',
        ],
        // A wildcard: naming the pool would make the pool and its trigger depend on each other.
        resources: [`arn:aws:cognito-idp:${this.region}:${this.account}:userpool/*`],
      }),
    );
    this.userPool.addTrigger(cognito.UserPoolOperation.PRE_SIGN_UP, link);

    const idps = providers.map((provider) => this.identityProvider(provider));

    this.userPool.addDomain('Domain', {
      cognitoDomain: { domainPrefix: props.domainPrefix },
      managedLoginVersion: cognito.ManagedLoginVersion.CLASSIC_HOSTED_UI,
    });

    if (props.customDomain) {
      const custom = this.userPool.addDomain('CustomDomain', {
        customDomain: {
          domainName: props.customDomain.name,
          certificate: acm.Certificate.fromCertificateArn(this, 'SignInCert', props.customDomain.certificateArn),
        },
        managedLoginVersion: cognito.ManagedLoginVersion.CLASSIC_HOSTED_UI,
      });
      const cfn = custom.node.defaultChild as cognito.CfnUserPoolDomain;
      new cdk.CfnOutput(this, 'CustomDomainTarget', {
        value: `CNAME ${props.customDomain.name} -> ${cfn.attrCloudFrontDistribution}`,
        description: 'Add to DNS for the custom sign-in domain',
      });
    }

    // The app: a public client (no secret) using PKCE for Apple and Google,
    // and choice-based sign-in (USER_AUTH) for email codes.
    this.client = this.userPool.addClient('App', {
      userPoolClientName: 'ios',
      generateSecret: false,
      authFlows: { user: true },
      preventUserExistenceErrors: true,
      enableTokenRevocation: true,
      accessTokenValidity: cdk.Duration.hours(1),
      idTokenValidity: cdk.Duration.hours(1),
      refreshTokenValidity: cdk.Duration.days(365),
      supportedIdentityProviders: [
        cognito.UserPoolClientIdentityProvider.COGNITO,
        ...providers.map((p) => (p === 'apple' ? cognito.UserPoolClientIdentityProvider.APPLE : cognito.UserPoolClientIdentityProvider.GOOGLE)),
      ],
      oAuth: {
        flows: { authorizationCodeGrant: true },
        scopes: [
          cognito.OAuthScope.OPENID,
          cognito.OAuthScope.EMAIL,
          cognito.OAuthScope.PROFILE,
          cognito.OAuthScope.COGNITO_ADMIN, // lets the app delete its own user
        ],
        callbackUrls: [APP_CALLBACK],
        logoutUrls: [APP_SIGNED_OUT],
      },
    });
    for (const idp of idps) this.client.node.addDependency(idp);

    new cdk.CfnOutput(this, 'UserPoolId', { value: this.userPool.userPoolId });
    new cdk.CfnOutput(this, 'AppClientId', { value: this.client.userPoolClientId });
    new cdk.CfnOutput(this, 'SignInDomain', {
      value: `${props.domainPrefix}.auth.${this.region}.amazoncognito.com`,
      description: 'Apple and Google redirect to https://<this>/oauth2/idpresponse',
    });
  }

  private handler(id: string, dir: string): lambda.Function {
    return new lambda.Function(this, id, {
      runtime: lambda.Runtime.NODEJS_22_X,
      architecture: lambda.Architecture.ARM_64,
      handler: 'index.handler',
      code: lambda.Code.fromAsset(path.join(__dirname, '..', 'lambda', dir)),
      timeout: cdk.Duration.seconds(5),
      memorySize: 256,
      logGroup: new logs.LogGroup(this, `${id}Logs`, {
        retention: logs.RetentionDays.ONE_MONTH,
        removalPolicy: cdk.RemovalPolicy.DESTROY,
      }),
    });
  }

  private identityProvider(provider: SocialProvider): cognito.IUserPoolIdentityProvider {
    const secret = (name: string, field: string) =>
      cdk.SecretValue.secretsManager(`mybinder/auth/${name}`, { jsonField: field });
    const attributeMapping: cognito.AttributeMapping = {
      email: cognito.ProviderAttribute.other('email'),
      emailVerified: cognito.ProviderAttribute.other('email_verified'),
    };
    if (provider === 'google') {
      return new cognito.UserPoolIdentityProviderGoogle(this, 'Google', {
        userPool: this.userPool,
        clientId: secret('google', 'clientId').unsafeUnwrap(),
        clientSecretValue: secret('google', 'clientSecret'),
        scopes: ['openid', 'email', 'profile'],
        // Changing this resource also re-reads its secret from Secrets Manager.
        attributeMapping: { ...attributeMapping, fullname: cognito.ProviderAttribute.GOOGLE_NAME },
      });
    }
    return new cognito.UserPoolIdentityProviderApple(this, 'Apple', {
      userPool: this.userPool,
      clientId: secret('apple', 'servicesId').unsafeUnwrap(),
      teamId: secret('apple', 'teamId').unsafeUnwrap(),
      keyId: secret('apple', 'keyId').unsafeUnwrap(),
      privateKeyValue: secret('apple', 'privateKey'),
      scopes: ['email', 'name'],
      attributeMapping,
    });
  }
}
