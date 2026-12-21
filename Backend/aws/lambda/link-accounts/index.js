// Pre sign-up. One person, one account, whichever way they sign in: the
// first Apple or Google sign-in is linked to the email user with the same
// verified address (made here if there isn't one yet), so the token's `sub`
// (the app's user id) is the same for email codes, Apple and Google.
const crypto = require('node:crypto');

const PROVIDERS = { google: 'Google', signinwithapple: 'SignInWithApple' };

function makeHandler(client) {
  return async (event) => {
    if (event.triggerSource !== 'PreSignUp_ExternalProvider') return event;
    const attrs = event.request?.userAttributes ?? {};
    const email = (attrs.email ?? '').trim().toLowerCase();
    if (!email || String(attrs.email_verified) !== 'true') return event;

    const split = event.userName.indexOf('_');
    const providerName = PROVIDERS[event.userName.slice(0, split).toLowerCase()];
    const providerUserId = event.userName.slice(split + 1);
    if (split < 1 || !providerName || !providerUserId) return event;

    const poolId = event.userPoolId;
    const found = await client.send('ListUsers', { UserPoolId: poolId, Filter: `email = "${email.replace(/"/g, '')}"` });
    let user = (found.Users ?? []).find((u) => u.UserStatus !== 'EXTERNAL_PROVIDER');
    if (!user) {
      const created = await client.send('AdminCreateUser', {
        UserPoolId: poolId,
        Username: email,
        MessageAction: 'SUPPRESS',
        UserAttributes: [
          { Name: 'email', Value: email },
          { Name: 'email_verified', Value: 'true' },
        ],
      });
      user = created.User;
      // Nobody signs in with this password; it only moves the user out of
      // FORCE_CHANGE_PASSWORD so email codes work for them too.
      await client.send('AdminSetUserPassword', {
        UserPoolId: poolId,
        Username: user.Username,
        Password: `${crypto.randomBytes(24).toString('base64')}Aa1!`,
        Permanent: true,
      });
    }
    await client.send('AdminLinkProviderForUser', {
      UserPoolId: poolId,
      DestinationUser: { ProviderName: 'Cognito', ProviderAttributeValue: user.Username },
      SourceUser: { ProviderName: providerName, ProviderAttributeName: 'Cognito_Subject', ProviderAttributeValue: providerUserId },
    });
    return event;
  };
}

// The Lambda runtime ships the AWS SDK v3; tests pass their own client.
function sdkClient() {
  const sdk = require('@aws-sdk/client-cognito-identity-provider');
  const client = new sdk.CognitoIdentityProviderClient({});
  return { send: (name, input) => client.send(new sdk[`${name}Command`](input)) };
}

let live;
exports.handler = (event) => (live ??= makeHandler(sdkClient()))(event);
exports.makeHandler = makeHandler;
