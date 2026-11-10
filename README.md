![Pantry — Flutter Recipe App, 2M+ recipes with ApiClay](docs/branding/repository-cover.png)

# Pantry — Flutter Recipe App with ChatGPT and ApiClay

Build **Pantry**, a Flutter Android recipe app with a cream and forest-green interface, live search, ingredients, cooking steps and links to the original recipe publisher. One app, one repository, its own private local backend.

**Stack:** Flutter · Dart · Android · Node.js · ApiClay Recipe API · ChatGPT

The live ApiClay collection reported **2,231,142 recipes** on 2026-11-09. A search for pasta returned 27,577 matches. This source is MIT licensed and free to use; API request pricing and recipe-content terms are separate. Do not describe the service as unlimited free API access.

## Follow the build

1. Use `prompts/recipe-01-ui.txt` in ChatGPT. It generates the sample-data UI and widget tests. The UI checkpoint is saved in `tutorial/` as text files you can copy into `lib/main.dart` and `test/widget_test.dart`.
2. Run the tests. `prompts/recipe-01b-fix-tests.txt` shows how the real scrolling/test failures were fed back to ChatGPT.
3. Sign in to [ApiClay's actual Recipe playground](https://apiclay.com/api/foodrecipe). Enter this JSON in **Request body**, then click **Send request**:

```json
{"searches":[{"q":"pasta"}]}
```

4. Wait for HTTP **200**. Inspect `results[0].found`, `out_of`, and `hits[].document`. The document contains `title`, `ingredients_with_measurements`, `directions` and `link`. It does not supply recipe photos or cooking times.
5. Copy cURL. Replace the token with `YOUR_APICLAY_TOKEN` before putting the command into ChatGPT. Use `prompts/recipe-02-live-integration.txt` to build the backend and integrate the app.
6. Follow the commands below and search **pasta**, open a result, inspect its ingredients and steps, then search **paneer**.

## Requirements

Install [Flutter for Android](https://docs.flutter.dev/get-started/install), Android Studio with one Android emulator, and Node.js 22+. Run `flutter doctor` and fix Android toolchain issues first. Review the listing's current trial and price in ApiClay.

## Run the completed app

From the folder containing `pubspec.yaml`:

```sh
flutter pub get
flutter analyze
flutter test
cd server
npm test
cp .env.example .env
```

Privately open `server/.env` and replace the placeholder with your ApiClay account token. Keep this file on your machine. Never add the real token to Flutter, ChatGPT, GitHub, a screenshot or a recording. `.env` is excluded by `.gitignore`.

Start the backend and leave this terminal running:

```sh
npm start
```

Expected: `Pantry backend: http://127.0.0.1:8787`. In another terminal, check the backend:

```sh
curl http://127.0.0.1:8787/health
curl 'http://127.0.0.1:8787/recipes?q=pasta'
```

Expected: health JSON, then `total`, `collectionSize`, and a `recipes` list. The server maps the provider's fields to `id`, `title`, `ingredients`, `directions`, and `sourceUrl`.

Start an emulator through Android Studio. From the app root:

```sh
adb devices
adb -s emulator-5554 reverse tcp:8787 tcp:8787
flutter run -d emulator-5554
```

Use the device ID shown by `adb devices`. Search pasta and tap a result. The app shows data supplied by the provider; it does not invent images, cooking times or nutritional values. The original recipe opens in the external browser.

## Stop and troubleshoot

Quit Flutter with `q`, stop the backend with Ctrl+C, then run:

```sh
adb -s emulator-5554 reverse --remove tcp:8787
```

Close the emulator. If a search fails, check the backend terminal and repeat the same query in the real ApiClay playground. The local tutorial backend caches searches for five minutes and limits upstream attempts to 30 per hour. These limits do not replace production authentication.

## Source and release

Use [github.dev](https://docs.github.com/en/codespaces/the-githubdev-web-based-editor) for published file editing. It has no terminal or Flutter runtime; run builds locally. Review every upload for credentials. For an authenticated HTTPS backend, signing and Google Play preparation, see [ANDROID_RELEASE.md](ANDROID_RELEASE.md). No store publication is included in this tutorial.

Tests use an Android portrait viewport. The generated test's synchronous `testTextInput.hide()` call is intentionally not awaited. These corrections are included in this source.

## Recorded Android results

<img src="docs/pasta.png" width="240" alt="Recipe Android pasta result" /> <img src="docs/directions.png" width="240" alt="Recipe Android directions result" /> <img src="docs/paneer.png" width="240" alt="Recipe Android paneer result" /> 

See [validation.json](docs/validation.json) for the recorded checks and their limits.

## License

MIT for source code and included project artwork. The custom launcher icon and repository cover are in [docs/branding](docs/branding/README.md), with a 512px store icon and GitHub social preview. ApiClay and recipe-provider content terms remain separate.
