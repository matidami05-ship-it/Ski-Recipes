# Ski Recipes

An iPhone app for saving and cooking your recipes.

- **Import from any recipe website**: paste a link and it pulls in the title, photo, ingredients, steps, servings, times and category (reads the schema.org recipe data almost every recipe site publishes)
- **Save from Safari**: tap Share › Ski Recipes on any recipe page; it's imported the next time you open the app
- **Write your own** recipes with a photo from your library, one ingredient or step per line, and headings like "For the sauce:"
- **Library**: photo grid, search across titles, ingredients and tags, filter by Favorites or category, sort by newest, name, quickest, top rated or most cooked, plus "What Should I Cook?" for a random pick
- **Recipe page**: change the servings and every ingredient amount scales (fractions included: 1½ cups → 3 cups), tick off ingredients as you go, star rating, favorites, notes, link back to the original page
- **Cook Mode**: one big step at a time, screen stays awake, ingredients one tap away, and a timer button when a step mentions a time ("bake 25 minutes") that alerts you even with the phone locked
- **iPhone Duo**: fills both screens; on the inner display your recipes sit on one side of the fold and the open recipe on the other, and Cook Mode keeps the ingredients open beside the steps. Rotates to landscape too
- Share a recipe as text, copy the ingredient list (to paste into a grocery list), and track how many times you've made each one

## Install (TestFlight)

Every push to `main` builds, signs and uploads the app to TestFlight. Install it from the TestFlight app.

One-time setup (same as your other Ski apps):
1. This repo › Settings › Secrets and variables › Actions › New repository secret — add the same four secrets your other apps use:
   `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_CONTENT` (the full text of the .p8 file), `APPLE_TEAM_ID`.
2. After the first TestFlight run registers the app ID, create the app: App Store Connect › Apps › **+** › New App, bundle ID `com.skistudio.recipes`. Then re-run the TestFlight workflow.

Signing reuses the encrypted certificate in `signing/` (the same one your other apps use), so no new certificate is created per build.

## IPA (sideloading)

Every push to `main` also builds an unsigned `SkiRecipes.ipa` and attaches it to the newest release on this repo's **Releases** page. Sideload it with Sideloadly or AltStore. They re-sign it with your Apple ID.

## Project

SwiftUI + SwiftData, iOS 17+. The Xcode project is generated from `project.yml` with XcodeGen:

```
brew install xcodegen
xcodegen generate
open SkiRecipes.xcodeproj
```

- `SkiRecipes/` — the app (model, website importer, views)
- `SkiRecipesShare/` — the Share extension
- `Shared/` — the link queue the two share through an App Group
