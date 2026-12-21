// Pre token generation (V2). PostgREST switches to the database role named
// in the token's `role` claim, and auth.ensure_user() reads `email`
// (Backend/postgres/platform.sql). Cognito puts neither in the access token.
exports.handler = async (event) => {
  const email = event.request?.userAttributes?.email;
  const claims = { role: 'authenticated' };
  event.response = {
    claimsAndScopeOverrideDetails: {
      idTokenGeneration: { claimsToAddOrOverride: claims },
      accessTokenGeneration: { claimsToAddOrOverride: email ? { ...claims, email } : claims },
    },
  };
  return event;
};
