# Website: mybinder.tamago.studio

A static landing page in `website/` (plain HTML and CSS, no build step), deployed to
GitHub Pages by `.github/workflows/website.yml` on every push to `main` that touches it.
Pull requests run a link and asset check only.

| Page | URL |
|---|---|
| Home | https://mybinder.tamago.studio/ |
| Privacy Policy | https://mybinder.tamago.studio/privacy/ |
| Terms of Use | https://mybinder.tamago.studio/terms/ |
| Support | https://mybinder.tamago.studio/support/ (support@tamago.studio) |
| Share link viewer | https://mybinder.tamago.studio/s/?t=TOKEN (`website/s/`, `assets/share.js`; not indexed) |
| Universal links | https://mybinder.tamago.studio/.well-known/apple-app-site-association |

Style matches the app's restyle: white, ink `#111111`, gray `#575E6B`, Inter (self-hosted,
OFL, Latin subset), square corners, 1px ink outlined buttons, no Pokémon logos or official art
outside card images in screenshots.

## One-time setup (Owner)

1. **Turn on Pages.** github.com/Chris-Tamayo/bindle › Settings › Pages ›
   Build and deployment › Source: **GitHub Actions**. Then Actions › Website › Run workflow
   (or push any change under `website/`) to publish the first time.
2. **DNS at Squarespace.** account.squarespace.com › Domains › tamago.studio › DNS ›
   DNS Settings › Custom records › Add record:

   | Host | Type | Priority | Data |
   |---|---|---|---|
   | `mybinder` | CNAME | (blank) | `chris-tamayo.github.io` |

   Leave the existing tamago.studio records (the GitHub Pages A records for the main site,
   email) untouched.
3. **Custom domain.** Back in Settings › Pages › Custom domain: `mybinder.tamago.studio` ›
   Save. Wait for the DNS check to pass (minutes, occasionally up to an hour), then tick
   **Enforce HTTPS** once it's offered (the certificate can take up to ~24 hours).
4. **Optional, recommended:** verify the domain so nobody else can claim subdomains of it on
   GitHub Pages: github.com › Settings (your account) › Pages › Add a domain › `tamago.studio`,
   then add the TXT record it shows (Host `_github-pages-challenge-chris-tamayo`) in
   Squarespace. Skip if tamago.studio is already verified.

Check: `dig +short mybinder.tamago.studio CNAME` prints `chris-tamayo.github.io.`

## Updating

- The three steps show the top of real app screens in `website/assets/img/steps/` (720 px wide WebP cropped from 1206×2622 simulator shots, status bar removed, tab bar left below the cut). Take them as a guest on a temporary simulator, never from MyBinder Fresh
  . Update the text in the HTML when the app's wording changes.
- When the app is live, change the "Join the TestFlight beta" buttons in `website/index.html`
  to the App Store link.
- Header and footer are repeated in each page; edit all five HTML files together.
- Run `python3 .github/scripts/check_website.py website` before pushing.
