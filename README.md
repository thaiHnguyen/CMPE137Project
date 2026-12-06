# NoiReel

A mood-based movie and TV discovery app. Flutter frontend, Dart Frog + MySQL backend.

CMPE-137 SJSU, Fall 2026

## Members

- Thai Nguyen | thai.nguyen02@sjsu.edu
- Jan Michael Maturan | janmichael.maturan@sjsu.edu

## What works so far

### App

- **Home:** a random "Discovery" grid of posters; pull down to reshuffle.
- **Mood browsing:** a row per mood (Hopeful, Gloomy, Happy, Melancholy, Calm, Excited), ranked by how well each title fits the mood, not by popularity. Each mood has its own page.
- **Mood themes:** "How are you feeling today?" recolors the whole app to the chosen mood.
- **Mood from voice or a photo:** say how you feel, take a selfie or pick an image, and NoiReel suggests a mood on the device (TensorFlow Lite; nothing is uploaded).
- **Pick for me:** answer how you feel, whether to stay with it or regulate it, and how much time you have, then go through your 12 best matches.
- **Title details:** overview, cast, genres, ratings chart, mood tags with community votes, and titles with a similar mood.
- **Mood voting:** vote up to 3 moods per title; the mood with the most votes becomes its primary tag.
- **Reviews and logs:** rate in half stars, log the date watched, write a review (with a spoiler flag), like and comment on reviews.
- **Search:** by title, director, creator or cast, with results as you type.
- **Accounts and profile:** register, log in, profile photo, bio, and a "Greatest Of All Time" top 5.
- **Lists, Favorites and Watchlist:** create and reorder lists by drag and drop; save titles with one tap.

### Server

All routes are in [server/API.md](server/API.md).

A Dart Frog REST API over MySQL, covering accounts, browsing, search, mood voting, Pick for me, reviews, comments, lists and profiles. The catalog is imported from TMDB, and each title's starting moods come from its genres. All routes are listed in [server/API.md](server/API.md).

## Project structure

```
CMPE137Project/
├── NoiReel/                 Flutter app (the frontend)
│   ├── lib/
│   │   ├── main.dart        app entry point
│   │   ├── api/             HTTP client and data models
│   │   ├── auth/            log in, sessions, form checks
│   │   ├── screens/         one file per page (Home, Mood, Pick for me, Search, Profile, ...)
│   │   ├── services/        on-device mood detection from a photo (TensorFlow Lite)
│   │   ├── theme/           the 7 mood themes
│   │   └── widgets/         shared pieces (nav bar, poster card, star rating, ...)
│   ├── assets/models/       the two mood models (.tflite)
│   ├── test/                widget and unit tests
│   └── .env.example         template for NoiReel/.env
│
└── server/                  Dart Frog backend + MySQL
    ├── routes/              one file per API route (see server/API.md)
    ├── lib/                 DAOs (database access), models, auth and request checks
    ├── db/                  schema.sql (tables) and seed_moods.sql (moods)
    ├── bin/import_tmdb.dart fills the database with movies and TV shows from TMDB
    ├── test/                server tests
    └── .env.example         template for server/.env
```

There are **two `.env` files**: `server/.env` (database password and TMDB key) and `NoiReel/.env` (only the server's address). Neither is in the repo.

## How to run the project

Do these steps in order. The first setup takes about 30 minutes, most of it downloading titles. Commands are for Windows (PowerShell); macOS/Linux differences are noted.

### What you need

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (stable channel): Includes Dart. Run `flutter doctor` to check the install. 
- [MySQL Server 8 + MySQL Workbench](https://dev.mysql.com/downloads/installer/): Keep port **3306** and write down the **root password** you choose. 
- [Android Studio](https://developer.android.com/studio) with the Flutter plugin: For the Android emulator. Chrome works too, without voice/photo mood (see step 7). |
-  A TMDB API key: Free: create an account at [themoviedb.org](https://www.themoviedb.org/), then **Settings -> API**. Either the API Key or the Read Access Token works. Or use the API provided by Thai in the document submitted on CANVAS

### Step 1: Get the code

```
git clone https://github.com/thaiHnguyen/CMPE137Project.git
cd CMPE137Project
```

### Step 2: Create the database

You can use the `mysql` command line (recommended) or MySQL Workbench.

**Option A: command line.** `mysql` comes with MySQL Server. On Windows it's usually not on the PATH: add `C:\Program Files\MySQL\MySQL Server 8.0\bin` to your PATH (then open a new terminal), or type that full path before `mysql.exe`. Each command asks for your MySQL root password.

From the `server/` folder:

```
cd server
mysql -u root -p -e "CREATE DATABASE noireel;"
mysql -u root -p noireel -e "source db/schema.sql"
mysql -u root -p noireel -e "SHOW TABLES;"
```

The last command lists the tables. Keep the `noireel` in the second command, or you get "No database selected". (`-e "source ..."` is used instead of `< file` because PowerShell doesn't support `<`.)

**Option B: MySQL Workbench.**

1. Connect to your local instance with your root password and run `CREATE DATABASE noireel;`.
2. Refresh the **Schemas** panel, then **double-click `noireel`** so it's bold (the default database). Skipping this gives "No database selected".
3. **File -> Open SQL Script →** `server/db/schema.sql`, then click the lightning bolt to run it.

> VS Code SQL extensions such as SQLTools may fail on `schema.sql`, because it creates a stored procedure with `DELIMITER //`. Use one of the two options above.

### Step 3: Set up the server

1. Install the Dart Frog CLI (once per computer):
   ```
   dart pub global activate dart_frog_cli
   ```
   If `dart_frog` isn't found afterward, add `%LOCALAPPDATA%\Pub\Cache\bin` (macOS/Linux: `~/.pub-cache/bin`) to your PATH and open a new terminal.
2. Install the server's packages from `server/` (run `cd server` first if you used Workbench in step 2):
   ```
   dart pub get
   ```
3. Create `server/.env` from the template:
   ```
   copy .env.example .env     # macOS/Linux: cp .env.example .env
   ```
   and fill it in (one `KEY=value` per line, no spaces around `=`, no quotes):
   ```
   DB_HOST=localhost
   DB_PORT=3306
   DB_NAME=noireel
   DB_USER=root
   DB_PASSWORD=your_mysql_root_password
   TMDB_API_KEY=your_tmdb_key
   ```

### Step 4: Fill the database

Still in `server/`:

1. Import movies and TV shows from TMDB:
   ```
   dart run bin/import_tmdb.dart --pages 1
   ```
   `--pages 1` takes a few minutes and is enough to try the app. Leave the flag off for the full catalog (about 15 minutes). It's safe to run again later; it never duplicates titles.
2. Add the 6 moods and give every title its starting moods (**once**, after the first import):
   ```
   mysql -u root -p noireel -e "source db/seed_moods.sql"
   ```
   The last lines show each mood with its title count. With Workbench instead: open `server/db/seed_moods.sql` and click the lightning bolt.

### Step 5: Start the server

From `server/`:

```
dart_frog dev
```

Leave this terminal open. Check http://localhost:8080/health in a browser. You should see:

```json
{"status":"ok","db":"connected"}
```

### Step 6: Set up the app

In a **new terminal**, from the repo root:

```
cd NoiReel
flutter pub get
copy .env.example .env     # macOS/Linux: cp .env.example .env
```

Set `NoiReel/.env` to the address the app uses to reach the server:

```
API_URL=http://10.0.2.2:8080
```

- **Android emulator:** `http://10.0.2.2:8080` (the emulator's name for your computer).
- **Chrome or desktop:** `http://localhost:8080`.

This file is bundled into the app, so never put passwords in it.

### Step 7: Run the app

**Android emulator (recommended, all features work):**

1. In Android Studio, **File -> Open ->** the `NoiReel` folder (not the whole repo).
2. **Device Manager -> + -> Create Virtual Device**, pick a phone such as the Pixel 7 Pro, download the recommended system image, then **Finish** and press **Run** on it.
3. With the emulator running, from `NoiReel/`:
   ```
   flutter run
   ```
   (or pick the emulator in the device dropdown and click **Run**). The first build takes several minutes.

**Chrome (quicker to start):** set `API_URL=http://localhost:8080`, then `flutter run -d chrome`. Voice and photo mood detection on the Mood tab only work on Android.

After changing `.env`, stop the app and run it again; hot reload doesn't pick it up.

### Step 8: Try it

1. **Profile -> Create account**, then log in.
2. **Home:** random posters; pull down to reshuffle. **Theme** recolors the app to a mood.
3. **Mood:** a row per mood; tap the mic or camera to detect your mood.
4. **Pick for me:** answer the three questions, then go through your 12 picks.
5. Open any title: rate it and vote moods with **⋮ → Review or log**, add it to a list, or read reviews.

### Run the tests

```
cd NoiReel
flutter test

cd ../server
dart test
```

### Build the app

From `NoiReel/`:

```
flutter build apk --release    # Android: build/app/outputs/flutter-apk/app-release.apk
flutter build web              # Web: build/web/
```

The build uses the `API_URL` in `NoiReel/.env` at build time, so set it first. To install the APK on a running emulator: `flutter install`.
