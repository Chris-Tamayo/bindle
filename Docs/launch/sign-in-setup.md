# Sign-in setup (owner steps)

The app signs in through Supabase Auth with Apple, Google or an emailed
one-time code. Apple is already set up. Google and email need these steps in
dashboards only the owner can reach. Secrets go straight into the Supabase
dashboard; never paste them into chat or the repo.

## 1. Allow the app's return address (Google)

Supabase dashboard > Authentication > URL Configuration > Redirect URLs >
Add URL: `bindle://auth-callback`

## 2. Google OAuth client (Google)

1. https://console.cloud.google.com > create or pick a project.
2. APIs & Services > OAuth consent screen: User type External; app name,
   support email, and the app's privacy policy URL; scopes: `openid`, `email`,
   `profile` (the defaults). Publish the app when ready for the public
   (Testing mode only lets listed test users sign in).
3. APIs & Services > Credentials > Create credentials > OAuth client ID >
   Application type **Web application**.
   - Authorized redirect URIs: `https://hzaoaxicbgthpyuxmmsh.supabase.co/auth/v1/callback`
4. Copy the Client ID and Client secret.
5. Supabase dashboard > Authentication > Sign In / Providers > Google:
   enable, paste Client ID and Client secret, save.

No iOS client ID or Google SDK is needed: the app opens Supabase's Google
page in a private browser sheet and gets a code back (OAuth with PKCE).

## 3. Email codes (email)

1. Supabase dashboard > Authentication > Sign In / Providers > Email: enabled.
2. Authentication > Email Templates > **Magic Link**: make the body show the
   code, e.g. `<p>Your MyBinder code is <strong>{{ .Token }}</strong></p>`,
   and remove the link. Subject: "Your sign-in code".
3. Authentication > Emails > SMTP Settings: set up a custom SMTP sender
   (for example Resend, Postmark or Amazon SES). Supabase's built-in sender
   only delivers to the project's team members and a few emails an hour, so
   real users won't get codes without this.
