# Nummly

Recipes adapted to a child's food allergies and age.

The substitution engine is deterministic: versioned tables decide every swap,
never a language model. An AI writes and illustrates; the tables decide.

**Nummly is not medical advice.** The swap tables and age guidance are a
starting point and must be reviewed by a professional before real use. For a
diagnosed allergy, the allergist's plan always takes precedence.

## Layout

    engine/         The substitution engine (JavaScript) and its native bridge
    data/           Allergen families, ingredients, substitutions, recipes
    ingest/         Importing external recipes: lexicon, normalizer, adapters
    generation/     Recipe and image generation, vision check, coherence check
    tools/          Gap report, publishing, rolling weeks, the monthly cycle
    server/         API, entitlements, ratings and Apple verification
    ios/            The native SwiftUI app
    tests/          The test suite — `node tests/test.js`

## Build

Actions → **Debug Nummly** or **Release Nummly** → Run workflow.

- **Debug Nummly**: unsigned IPA in the `debug` draft release
- **Release Nummly** (default branch only): unsigned IPA in a draft release to publish

Actions → **TestFlight Nummly** signs the app and sends it to TestFlight, then
adds the draft release. Setup is in `docs/APP-STORE.md`.

Release and TestFlight ask for the version and the changelog, its items separated by `;`.
Debug uses `MARKETING_VERSION` in `ios/project.yml`. The build number is the commit count.

## Everyday commands

    node tests/test.js                    the test suite, run before every push
    node tools/gaps.js                    where recipes are missing
    node tools/cycle.js                   the full monthly cycle
    node tools/weeks.js                   rolling-window status
    node tools/publish.js                 write dist/ for the server
    node server/server.js                 run the API locally

## Photos

Every double-click launcher lives in `launchers/` and runs from the project
root, whatever folder it is opened from.

    PHOTOS.command           makes the missing photos; they wait for the review page
    PHOTOS-REDO.command      remakes the photos marked Redo, and those made with another model
    PHOTOS-TRIAL.command     ten recipes with the selected model, to compare models (tab Trial)
    PHOTOS-REVIEW.command    each new photo beside the one in the app; Done publishes
    PHOTOS-SHRINK.command    remakes the app's JPEG copies of every photo

No photo reaches the app before a person chooses it on the review page, a
first photo included, and no recipe reaches the app without its chosen
photo: until then it is held back from the catalogue, card and body. `tools/publish.js` applies one rule to every photo
(`publishable` in `generation/images.js`): chosen by a person, checked by the
vision, made by a model whose licence allows a paid app
(`generation/image-models.js`), at least 1320 px wide, and true to the
recipe's ingredients. Each photo records its model, seed and prompt, so it can
be drawn again. The 210 photos the automatic check approved before this rule
are listed in `generation/images/approved-before-review.json`, a closed list,
and wait under To confirm on the review page. Every generation is kept on the
Mac in `~/Documents/Nummly photo history`, outside the repository.

## What the engine guarantees

An adapted recipe never contains an avoided allergen. Allergens are derived
from the ingredient catalogue, never read from external labels. When no safe
substitute exists the recipe is marked `non_adaptable` with a blocking
alert — never a silent removal.

Verified on thousands of profile × age combinations by the test suite.

## Language

The codebase, file names and base UI strings are English. French is a
translation (`ios/App/App/Localization/fr.lproj`).

Recipe content and the engine's safety messages are English only: the
French interface shows them as written.
