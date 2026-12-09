# Publishing Nummly on the App Store

What remains lives on Railway, in Draw Things, on GitHub and in App Store
Connect, and nobody can do it in your place. The values below assume the
pre-submission audit of build 246 and its fixes in build 247.

## 1. Railway — the server

Hobby plan, in the same workspace as Germily, region US East (Virginia).
New Project → Deploy from GitHub repo → this repository. Leave the root
directory empty: the server reads `engine/`, `dist/`, `data/` and `images/`.
Keep one replica and attach a volume mounted at `/data`. Variables:

    NODE_ENV                  production
    DATA_DIR                  /data — accounts, ratings and the product cache
    CLIENT_IP_HEADER          x-real-ip — the client's address, set by Railway
    NUMMLY_CONTACT            your real e-mail address
    NUMMLY_PRIVACY_OFFICER    your name and role, e.g. "Jane Doe, founder"
    ADMIN_TOKEN               the same phrase as in secrets.txt
    APPLE_TEAM_ID             your team id (Membership details)
    APPLE_SIGNIN_KEY_ID       the id of a key with Sign in with Apple enabled
    APPLE_SIGNIN_KEY          that key's .p8 contents

  - NUMMLY_CONTACT appears on the legal pages and in the app's Settings ›
    Help › Write to us. Without it the pages show contact@nummly.example and
    the app shows no Write to us row.
  - CLIENT_IP_HEADER is not optional: without it the address comes from
    X-Forwarded-For, which the client writes, and every rate limit can be
    dodged.
  - The last three let Delete account revoke the sign-in at Apple, as Apple
    asks. They also seal Apple's refresh token at rest. Without them the
    account and its ratings are still deleted.
  - Never set `ALLOW_INSECURE_LOGIN`. In production the server refuses to
    start with it, and refuses to start without `DATA_DIR`.

Networking → Generate Domain must give `nummly-production.up.railway.app`:
the app, the cycle and the Open Food Facts user agent use that address, and
a test checks that every file names the same one. Another address means
changing `NummlyServerURL` in `ios/project.yml` and following the test.

The spending limit on the workspace Usage page covers Germily too: at the
hard limit Railway stops both services. Photos are most of the traffic. The
server limits each address to 300 API reads a minute; photos are not counted.

The server deletes expired sessions, and Apple notices for a transaction no
account holds a month after its period ends, at start and once a day.

## 2. Draw Things — only a model whose licence allows a paid app

PHOTOS.command reads the model selected in Draw Things and refuses any model
not listed in `generation/image-models.js`: FLUX.1 [schnell], FLUX.2 [klein]
4B, Z-Image Turbo, Qwen-Image 2512 (all Apache-2.0), and FLUX 3 Image Klein
(FLUX Kommunity License: free for commercial outputs only under US$5M of
yearly revenue, outputs reviewed and AI use disclosed, licence revocable on
notice — to confirm with the lawyer before choosing it). FLUX.1 [dev], FLUX.1
Krea [dev], FLUX.2 [klein] 9B, Qwen-Image 2.1 (research only), Ideogram 4
(non-commercial weights) and Krea 2 (US$1M cap, revocable on 30 days) are
refused. PHOTOS-TRIAL.command compares models on ten recipes first. Every photo
records its model; the 210 photos made before that record none, so they are
regenerated with a listed model, one night on the Mac, then chosen on the
review page, before submitting.

The app and the terms say each recipe photo is either AI-generated or a real
photo; the manifest records which (`origin`).

## 3. GitHub — the repository stays private

Settings › General › Danger Zone must read "Private". The repository holds
every paid recipe body, and the test builds (`release.yml`) bundle all of
them with the Premium switch. Never publish a "Release Nummly" draft.

## 4. App Store Connect — the app

### App information

| Field | English (U.S., Canada) | French (Canada) |
|---|---|---|
| Name | Nummly | Nummly |
| Subtitle | Allergy-friendly family meals | Repas adaptés aux allergies |
| Keywords | allergy,recipes,toddler,baby food,meal plan,dairy free,egg free,nut free,picky eater,grocery,scanner | allergies,recettes,bambin,bébé,menu,sans lactose,sans oeufs,sans noix,épicerie,famille,scanner |
| Privacy Policy URL | https://nummly-production.up.railway.app/en/privacy | https://nummly-production.up.railway.app/fr/privacy |
| Support URL | https://nummly-production.up.railway.app/en/support — page to write first (section 11) | https://nummly-production.up.railway.app/fr/support |

  - Categories: Food & Drink, then Lifestyle. Never the Kids category.
  - License Agreement: paste the text of /en/terms (it holds the clauses
    Apple requires), and end the description with the terms link.
  - Copyright: © 2026 followed by your legal name.
  - Content rights: yes — Open Food Facts data (ODbL), credited in the app.
  - Availability: Canada and the United States; manual release.
  - Description, to adapt: "Nummly plans a week of meals and snacks for your
    family and adapts each recipe to your child's food allergies and age.
    Swaps come from fixed tables, never from AI. Scan a package to check its
    ingredient list. Everything about your child stays on your phone.
    Nummly is not medical advice." Never "for kids" or "for children" in the
    name, subtitle or screenshots, and never "guaranteed allergen-free".

### App Privacy

Data collection: yes. Four types, none used for tracking:

| Category › type | Linked to the user | Purpose |
|---|---|---|
| Identifiers › User ID | Yes | App Functionality |
| Purchases › Purchase History | Yes | App Functionality |
| User Content › Other User Content | Yes | App Functionality |
| Search History › Search History | No | App Functionality |

  - User ID is the Sign in with Apple identifier; Purchase History is the
    subscription's transaction, product and status, linked to the account;
    Other User Content is the star ratings; Search History is the scanned
    barcodes, kept in the product cache by product, never by user.
  - Everything else: not collected. Leave Health & Fitness unticked: the
    allergies, the child's age and the age range iOS shares are processed
    on the device only, which Apple does not count as collection.
  - `ios/App/App/PrivacyInfo.xcprivacy` declares the same four types.

### Age rating

Expected result: 13+.

| Question | Answer |
|---|---|
| Parental Controls | No |
| Age Assurance | No |
| Unrestricted Web Access | No |
| User-Generated Content | No |
| Social Media | No |
| Messaging and Chat | No |
| Shared Location | No |
| Advertising | No |
| Profanity or Crude Humor | None |
| Horror/Fear Themes | None |
| Alcohol, Tobacco, or Drug Use or References | None |
| Dating and Relationships | No |
| Medical or Treatment Information | Infrequent |
| Health or Wellness Topics | Yes |
| Sexual content, nudity, violence, gambling, contests, loot boxes | None |

Medical or Treatment Information is the allergy substitution guide and the
"call 911" instruction; Frequent would give 16+, also defensible. In Texas a
rating changed after launch counts as a significant change: set it right
the first time.

### Export compliance

The app uses only the system's HTTPS and CryptoKit's SHA-256 for the
sign-in nonce: exempt, no documentation. `ITSAppUsesNonExemptEncryption` is
false in `ios/project.yml`, so the question does not come back each build.

### Screenshots

iPhone 6.9" (1320 × 2868; an iPhone Pro Max produces it). Fictional data,
the child named Emma, no price or discount in the images. Put the scanner
and the offline use in the first two: a reviewer looks at screenshots
before opening the app, and those two cannot be a website. Check the sizes
on Apple's Screenshot specifications page the day you upload.

## 5. App Store Connect — the subscription

  - Before anything: the Paid Applications agreement, banking and tax
    information active, or the purchase fails during review.
  - One subscription group, "Nummly Premium", display names in English and
    French.
  - Products, with exactly these identifiers:
      ca.nummly.sub.monthly   (1 month)
      ca.nummly.sub.yearly    (1 year)
  - Introductory offer: 7 days free on each. The app shows the trial only
    to an Apple account that can still have it.
  - Family Sharing: the test configuration turns it on. Once on in App
    Store Connect it cannot be turned off; decide before.
  - Each product needs a review screenshot (the purchase screen) and must
    be SUBMITTED with the binary — a pending purchase not attached to the
    build rejects the build.
  - App Store Server Notifications, version 2, production and sandbox:
      https://nummly-production.up.railway.app/api/webhook/apple
    The same address acknowledges RESCIND_CONSENT, the notice a parent's
    withdrawn consent sends in Texas.

## 6. Sign in with Apple and the age range

  - Certificates, Identifiers & Profiles › Identifiers › ca.nummly.app: tick
    Sign in with Apple and Declared Age Range. The archive signs with
    `ios/App/App/Store.entitlements`, which asks for both.
  - In the same Sign in with Apple configuration, Server-to-Server
    Notification Endpoint:
      https://nummly-production.up.railway.app/api/webhook/apple-id
    A user who stops using Sign in with Apple with Nummly, or deletes their
    Apple Account, loses the account and its ratings there; the app ends its
    session when iOS reports the sign-in revoked.
  - Where an age-assurance law applies, the app asks iOS for the age range
    once per launch and keeps the answer on the phone. What a minor's range
    changes is the lawyer's question (section 11).

## 7. Review notes — paste into App Review Information

Fill the three brackets: three barcodes verified in Open Food Facts the day
you submit, your e-mail and your phone. The server's product cache starts
empty, so each code is looked up live; a scanner that finds nothing during
review reads as a broken scanner.

    Who Nummly is for
    Nummly is for parents and caregivers of young children with food
    allergies. It plans a week of meals and snacks and adapts every recipe,
    on the device, to the child's avoided allergens and age. The
    substitutions come from fixed, versioned tables covering Health Canada's
    11 priority allergens; no language model makes a safety decision. It is
    not a generic recipe collection: the adaptation engine, the per-child
    verdicts, the allergen-aware shopping list and the barcode check are the
    product.

    No account is needed
    Everything works without signing in. Sign in with Apple is optional and
    only makes a parent's star ratings count once in the shared Top rated
    ranking. It asks for no name and no email. To delete it: Family tab >
    gear > Account > Delete account. This removes the account and its
    ratings and revokes Sign in with Apple. The confirmation says that
    deleting the account does not cancel a subscription, and offers Manage
    subscription.

    What stays on the device
    A child's first name, age, allergens, notes and first-tastes log are
    stored only on the iPhone. The server receives the optional Sign in with
    Apple identifier, star ratings with an age band, the subscription
    status, and scanned barcodes to look up the product. There are no
    analytics, no ads and no tracking. AI tools were used only to draft
    recipe text and illustrations before publication; no user data is sent
    to any AI service.

    How to test
    1. First launch: tap an allergen in the live demo and watch the recipe
       adapt. Then pick an age (try 9 months) and tick Milk and Eggs. The
       first name is optional.
    2. Recipes tab: one meal and one snack per day. Open a recipe: each
       replaced ingredient shows what it replaces and the ratio, and an
       ingredient left out is struck through. A recipe the child cannot have
       says why at the top and does not open cooking mode. Tap Start cooking
       for the step-by-step mode: its safety notes appear on the steps they
       concern. When chicken replaces fish, the steps give a safe core
       temperature instead of the fish's cue.
    3. Scan tab (needs a connection): point the camera at a packaged food
       barcode, or tap Enter the code and type one of these: [three
       barcodes]. The verdict says what the listed ingredients contain and
       asks the parent to check the package. A "may contain" line is shown
       to the parent, never decided for them. Only the product number is
       sent to the server.
    4. Subscription: Family tab > gear > See plans, or the card under the
       week. Monthly and Yearly plans in one group, with a 7-day free trial
       for eligible Apple accounts. The amount billed is the largest price
       on the screen. Restore Purchases, Terms and Privacy are on the same
       screen. A subscription opens last week and next week,
       swapping a dish, alternate app icons, the widget and the first-tastes
       log.
    5. Offline: after the first launch with a connection, turn on Airplane
       Mode and reopen. The downloaded week, recipes, shopping list, cooking
       mode and an active subscription keep working. A barcode of a product
       sold in Canada is answered from a copy of Open Food Facts shipped in
       the app, marked as an offline copy with its date.
    6. Widget: long-press the Home Screen, tap +, choose Nummly.

    Safety notices
    Every recipe page and the About screen state that Nummly is not medical
    advice and that an allergist's plan takes precedence. The recipe
    ingredients and the shopping list remind the parent to check the label
    of every package. About and First tastes say to call 911 at signs of a
    severe reaction. Nothing in the app or on the store page claims a
    product or recipe is guaranteed allergen-free.

    No hidden features
    The App Store build has no debug menu, no test switch and no remotely
    enabled feature.

    Product data
    Open Food Facts (ODbL), credited on every product sheet.

    Backend
    https://nummly-production.up.railway.app stays online for the whole
    review.

    Contact
    [e-mail] · [phone]

## 8. The likely rejections, and the answer

  - 4.2 Minimum functionality — the classic risk for an app that looks
    like a site. The answer is a demonstration, not an argument: the
    scanner and offline use in the first two screenshots and in the notes.
  - 3.1.1 and 3.1.2 In-app purchase — no path to a web checkout anywhere,
    no text that says "cheaper on our site", Restore visible without a
    subscription, and the amount billed more prominent than the trial.
  - 1.4.1 Physical safety — an allergy app touches safety. What helps: the
    notices, no promise of diagnosis, "check the label" wherever a package
    is involved, and a core temperature wherever a swap changes how a
    protein is cooked.

## 9. The binary

  - Actions → TestFlight Nummly builds, signs and uploads it.
    It needs four repository secrets: APPLE_TEAM_ID, ASC_KEY_ID,
    ASC_ISSUER_ID and ASC_KEY_P8 (an App Store Connect API key with the
    Admin role, which cloud-managed signing needs).
  - Before uploading, the step "Inspect the App Store IPA" prints what App
    Review will receive: the Info.plist with the Xcode and SDK versions, the
    entitlements of the app and the widget, the bundled files, and strings
    only a test build should hold. Each problem is a yellow warning on the
    run's summary; read them before submitting.
  - The version is typed at launch, or MARKETING_VERSION in ios/project.yml
    when left empty; the build number is the commit count.
  - TestFlight first, with an external group, so the build goes through
    Beta App Review before the real submission: install, open the scanner,
    buy in the sandbox, restore, airplane mode, Sign in with Apple, a
    rating, Delete account.

## 10. Before every submission

  - [ ] node tests/test.js passes in full
  - [ ] The "Inspect the App Store IPA" step shows no warning
  - [ ] The in-app purchases are submitted WITH the version
  - [ ] Prices and durations shown match App Store Connect
  - [ ] Airplane mode: the app opens and stays usable, Premium included
  - [ ] The camera text says exactly what the camera is for
  - [ ] No web payment link in the app
  - [ ] Screenshots show the scanner and offline use
  - [ ] The medical notice is on every recipe page and in About, and at
        the end of the week on the Recipes tab
  - [ ] Open Food Facts attribution is visible on the product sheet
  - [ ] The three test barcodes in the notes resolve today
  - [ ] The legal pages show your contact and your name, not placeholders
  - [ ] The Support URL opens a support page, not the terms
  - [ ] A typed barcode (Scan tab > Enter the code) returns a verdict
  - [ ] The age-rating questionnaire includes Shared Location and Dating
        and Relationships, answered No (required by 12 January 2027)

## 11. Open items

Known to be pending, in the order they unblock each other.

  - [ ] **Contact and privacy officer.** On 6 December 2026 the live pages
        showed placeholders for NUMMLY_PRIVACY_OFFICER and NUMMLY_CONTACT.
        Set both on Railway (section 1).
  - [ ] **Legal review.** A Québec lawyer reads the Terms and the Privacy
        Policy before submission, with the fifteen questions of the audit.
        Pending answers that change the app: what to do when the age range
        says a minor, what counts as a significant change, and whether a
        child's data stays in the iCloud device backup.
  - [ ] **Law 25 documents.** A governance policy, a privacy impact
        assessment for hosting in the United States, an incident register.
  - [ ] **Privacy Policy, both languages.** Say that the age range iOS may
        share stays on the phone, and that a withdrawn Sign in with Apple
        deletes the account.
  - [ ] **Rebuild the product pack monthly.** PACK.command, then commit
        data/pack: the server's copy and the app's offline copy follow.
  - [ ] **Railway region.** Confirm it (section 1 says US East) and name it
        under "Where data is held", in both languages.
  - [ ] **Support page.** /en/support and /fr/support: how to write to us,
        how to cancel the subscription, how to delete the account.
  - [ ] **Wording review.** Build 249 replaced "already safe", "safe list",
        "can have these tonight" and "every one adapted" with facts; the
        lawyer confirms the new wording.
  - [ ] **Notice of changes.** The terms promise 30 days' written notice
        before a change that affects a subscription: decide how it reaches
        subscribers.
