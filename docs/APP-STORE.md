# Publishing Nummly on the App Store

Everything in the code is done. What remains lives on Railway, in Draw
Things and in App Store Connect, and nobody can do it in your place.
This file replaces the older `ios/APP-STORE-REVIEW.md`, which described a
test account, a collected e-mail and a `ContenuLocal.swift` that no longer
exist.

## 1. Railway — the server

Hobby plan, in the same workspace as Germily, region US East (Virginia).
New Project → Deploy from GitHub repo → this repository. Leave the root
directory empty: the server reads `engine/`, `dist/`, `data/` and `images/`.
Keep one replica and attach a volume mounted at `/data`. Variables:

    NODE_ENV                  production
    DATA_DIR                  /data — accounts, ratings and the product cache
    CLIENT_IP_HEADER          x-real-ip — the client's address, set by Railway
    NUMMLY_CONTACT            your real e-mail address (the legal pages show it)
    NUMMLY_PRIVACY_OFFICER    your name and role, e.g. "Jane Doe, founder"
    ADMIN_TOKEN               the same phrase as in secrets.txt
    APPLE_TEAM_ID             your team id (Membership details)
    APPLE_SIGNIN_KEY_ID       the id of a key with Sign in with Apple enabled
    APPLE_SIGNIN_KEY          that key's .p8 contents

The last three let Delete account revoke the sign-in at Apple, as Apple
asks. Without them the account and its ratings are still deleted.

Never set `ALLOW_INSECURE_LOGIN`. In production the server refuses to start
without `DATA_DIR`.

Without NUMMLY_CONTACT the pages show contact@nummly.example — make sure that
address exists, or set the variable.

Networking → Generate Domain must give `nummly-production.up.railway.app`:
the app, the cycle and the Open Food Facts user agent use that address, and
a test checks that every file names the same one. Another address means
changing `NummlyServerURL` in `ios/project.yml` and following the test.

The spending limit on the workspace Usage page covers Germily too: at the
hard limit Railway stops both services. Photos are most of the traffic.

## 2. Draw Things — one question to settle BEFORE submitting

Open Draw Things and read the name of the selected model.
  - FLUX.1 [schnell], SDXL, SD 1.5: commercial use permitted. Nothing to do.
  - FLUX.1 [dev]: NON-commercial. The 55 photos must be regenerated with
    [schnell] — PHOTOS.command does it, one night on the Mac.

## 3. App Store Connect — the app

  - Privacy Policy URL: https://nummly-production.up.railway.app/privacy
  - Support URL: https://nummly-production.up.railway.app/terms (or your own site)
  - Description: end it with this line — Apple requires it for a
    subscription that uses the standard EULA:
      Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
    (or put https://nummly-production.up.railway.app/terms in the EULA field)
  - App Privacy questionnaire: two types, both linked to the user, used for
    App Functionality, never for tracking — Identifiers → User ID (the Sign
    in with Apple identifier) and User Content → Other User Content (the
    ratings). Nothing else: no analytics, purchases are Apple's. Do NOT tick
    "Health & Fitness": a parent's stated food preference is not a health
    record, and the tick invites a heavier review for nothing.
  - Age rating 4+. Primary category Food & Drink, secondary Lifestyle.
    Do NOT submit to the Kids category — the app is for parents. Never
    write "for children" in the title, subtitle or screenshots; write "for
    parents" or "for the family".
  - Screenshots: iPhone 6.7" and 6.1" (iPhone only). Put the scanner and
    the offline mode in the FIRST TWO: a reviewer looks at screenshots
    before opening the app, and those two cannot be a website.

## 4. App Store Connect — the subscription

  - One subscription group.
  - Products, with exactly these identifiers:
      ca.nummly.sub.monthly   (1 month)
      ca.nummly.sub.yearly    (1 year)
  - Introductory offer: 7 days free on each — the app says so.
  - Each product needs a review screenshot (the app's paywall is enough)
    and must be SUBMITTED together with the binary — a pending IAP not
    attached to the build rejects the build.
  - Product localisations: French and English.

## 5. Review notes — paste into App Store Connect

    What the app does
    Nummly adapts recipes to a child's food allergies and age. The
    adaptation engine is deterministic: versioned tables decide every
    substitution, never a language model.

    Optional account
    Sign in with Apple is optional and only counts a parent's recipe
    ratings once in the shared ranking; it asks for no name and no email.
    Everything else works without it. Family tab → gear → Account → Delete
    account removes the account and its ratings. The subscription is
    StoreKit 2, with Restore Purchases on the same screen, visible without
    subscribing.

    Five-step walkthrough
    1. On first launch, tap an allergen in the demo and watch the recipe
       adapt; then enter a first name and an age (try 9 months) and tick
       Milk and Eggs.
    2. Recipes tab: the week, one meal and one snack a day. Open a recipe:
       every replaced ingredient is named, with the reason.
    3. Scan tab: point at any packaged food barcode. The app reads the
       ingredient list and returns a verdict. Test codes: [three common
       Canadian products you have verified yourself in Open Food Facts].
    4. Family tab → gear → Subscription: in-app purchase, two durations,
       Restore Purchases beside them.
    5. Put the device in airplane mode and reopen: everything already
       downloaded stays usable. That is the main use case — checking a
       recipe in a grocery aisle, often without signal.

    Native, not a website
    Camera barcode reading (AVFoundation), full offline use, profiles
    stored on the device, StoreKit 2, haptics. No web view.

    Medical content
    The app shows a notice on the week, in About and in the Terms: it is
    not medical advice and an allergist's plan takes precedence. Allergen
    tables follow Health Canada's priority allergen list.

    Product data
    Open Food Facts (ODbL) is consulted at scan time; attribution is shown
    on every product sheet.

Pick three real Canadian barcodes, verify them in Open Food Facts the day
you submit, and put them in the notes. A scanner that finds nothing during
review reads as a broken scanner.

## 6. The three likely rejections, and the answer

  - 4.2 Minimum functionality — the classic risk for an app that looks
    like a site. The answer is a demonstration, not an argument: the
    scanner and offline mode in the first two screenshots and in the notes.
  - 3.1.1 In-app purchase — no path to a web checkout anywhere. The
    subscription goes through StoreKit only (test it on the device), and
    no text says "cheaper on our site". Restore must be visible unsubscribed.
  - 1.4.1 Physical safety — an allergy app touches safety. What helps: the
    notices, no promise of diagnosis, and "read the label" whenever an
    ingredient is not recognised. Never write "guaranteed allergen-free"
    anywhere — not in the app, not on the store page.

## 7. The binary

  - Actions → TestFlight Nummly builds, signs and uploads it.
    It needs four repository secrets: APPLE_TEAM_ID, ASC_KEY_ID,
    ASC_ISSUER_ID and ASC_KEY_P8 (an App Store Connect API key with the
    Admin role, which cloud-managed signing needs).
  - The App ID ca.nummly.app has Sign in with Apple ticked (Certificates,
    Identifiers & Profiles → Identifiers): the archive signs with
    ios/App/App/Store.entitlements, which asks for it.
  - The version is typed at launch, or MARKETING_VERSION in ios/project.yml
    when left empty; the build number is the commit count.
  - TestFlight first: install, open the scanner, buy in the sandbox,
    restore, airplane mode, Sign in with Apple, a rating, Delete account.
    If one fails, the cause is in App Store Connect.

## 8. Before every submission

  - [ ] node tests/test.js passes in full
  - [ ] The in-app purchases are submitted WITH the version
  - [ ] Prices and durations shown match App Store Connect
  - [ ] Airplane mode: the app opens and stays usable
  - [ ] The camera text says exactly what the camera is for
  - [ ] No web payment link in the app
  - [ ] Screenshots show the scanner and offline use
  - [ ] The medical notice is visible on the week without scrolling
  - [ ] Open Food Facts attribution is visible on the product sheet
  - [ ] The three test barcodes in the notes resolve today

## 9. Open items

Known to be pending, in the order they unblock each other.

  - [ ] **Offline product pack.** Run PACK.command once, then ship the pack
        in the app. Until then every scan goes to the server, and the legal
        pages say so.
  - [ ] **After the pack**, in both languages: the Privacy Policy (scans
        answered on the phone; USDA FoodData Central for American products,
        CC0; the Canadian Open Food Facts set kept as a separate file, ODbL),
        the Terms' "Product scanning" section, and About › Licences (add
        USDA FoodData Central, CC0).
  - [ ] **Contact address.** On 6 December 2026 the live pages showed
        placeholders for NUMMLY_PRIVACY_OFFICER and NUMMLY_CONTACT. Set both
        on Railway (section 1), then add "Write to us" to Settings › Help with
        the same address.
  - [ ] **Railway region.** Confirm it (section 1 says US East) and name it
        under "Where data is held", in both languages.
  - [ ] **Server retention.** An expired session record is deleted only when
        presented again, and an Apple notice for a transaction no account
        holds is never deleted. A periodic sweep would bound both.
  - [ ] **Notice of changes.** The terms promise 30 days' written notice
        before a change that affects a subscription: decide how it reaches
        subscribers.
  - [ ] **Trial wording on the Recipes tab.** Its upsell says "Try 7 days
        free" even to an Apple account that cannot have the trial; the offer
        and the paywall already follow Subscription.trialDays.
  - [ ] **Legal review.** A Québec lawyer reads the Terms and the Privacy
        Policy before submission.
