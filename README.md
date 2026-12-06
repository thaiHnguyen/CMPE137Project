# NoiReel

A mood-based movie and TV discovery app. Flutter frontend, Dart Frog + MySQL backend.

CMPE-137 SJSU, Fall 2026

## Members

- Thai Nguyen | thai.nguyen02@sjsu.edu
- Jan Michael Maturan | janmichael.maturan@sjsu.edu

## What works so far

### App

- **Navigation bar:** Home, Search, Mood, Pick for me (compass) and Profile. The selected tab shows a filled icon in the theme's colors. Each tab keeps its own history, so a details page opens above the bar.
- **Home:** "Discovery", a grid of random posters. It reshuffles every time you tap Home, and when you pull down.
- **Mood tab:** one row of posters per mood (Hopeful, Gloomy, Happy, Melancholy, Calm, Excited), ranked by how well each title fits the mood, not by popularity. Tap a mood's name to open its own page: every title for that mood in a shuffled grid that loads more as you scroll.
- **Mood themes:** the **Theme** button opens "How are you feeling today?" and recolors the whole app to the chosen mood. The choice is saved on the device.
- **Title details page**: movie/show's detail information. 
   + Tap the poster to open it full screen, then pinch or double-tap to zoom the overview
   + Mood tags with community mood votes, cast and genres.
   + Ratings chart (a bar per half star, the average and the count) 
- **3 dots sheet** on a title's page: the title and year; **Favorite** (heart) and **Watchlist** (clock), which switch right away; **Review or log** (or **My review and log** once you've logged it); **Add to lists**; and **View poster**. A guest is asked to sign in.
- **Review or log** : the date you watched it (optional, today by default), a star rating in half stars, up to 3 **mood votes**, your review, and whether it has spoilers. x asks "Discard changes?" if anything changed; tick mark to save.
- **Your Review**: your photo and name, the title, your stars (and a heart if it's a favorite), the date watched, your moods and your review. Its 3 dots menu edits or deletes it.
- **Similar mood** (below Genres on a title's page): a poster grid of titles that share the title's main mood, or at least 3 of its mood tags, most alike first.
- **Reviews**: **Popular** (everyone's, most liked first) and **You** (your own) tabs, the top 5 with **All reviews** for the rest. Other people's spoiler reviews are hidden behind a warning.
- **A review's page**: the author, title, stars, heart and date watched, the review (a spoiler one stays hidden until **Show review**), **Like?** with the like count, then every comment on the same page, each with its own likes. The **+** button opens **Add Comment**. You can delete your own comments; the review's author can edit or delete the review from its 3 dots menu.
- **Search:**
  - Find movies and shows by title, director, creator or cast. Results appear as you type, and more load as you scroll.
  - Each result shows its poster, year and Movie/TV.
  - When nothing matches, it suggests trying fewer words.
- **Accounts:**
  - Log in with a username or email, or create an account, from the Profile tab.
  - You stay logged in after a restart. Sign out is in Profile Settings.
  - Errors show clearly: wrong password, the 15-minute lockout, suspended or banned accounts, and taken usernames.
- **Profile tab:** "Settings" at the top left, your name as the title, and four tabs: **Profile, Favorite, List, Watchlist**. A guest sees Log in and Create account.
  - **Favorite / Watchlist:** the titles you hearted or saved, in a poster grid. **Edit** works like editing a list (hold to drag, remove, add through search), without a name or description.
  - **Profile:** photo, name, @username · pronoun, bio, and **Greatest Of All Time**: 5 spots. Tap an empty spot to pick a title through search. Tap a filled one to view, replace or remove it.
  - **Profile Settings:** Sign out, photo (add, change or remove), name, email, bio and pronoun.
- **Lists** (the List tab on Profile):
  - The **+** button above the nav bar makes a new list: name, description, and entries added through search, kept in the order added. A guest is asked to register or sign in first.
  - Lists show as cards with their first posters. Tap one to see its entries in a poster grid.
  - The **…** menu on a list edits it (rename, change the description, add or remove entries, or **hold a poster to drag it** to a new spot) or deletes it ("Delete the list?").
  - Leaving the editor or Profile Settings with unsaved changes, through Back, Cancel, x or the nav bar, asks "Discard changes?" first.
- **Pick for me:** answer how you feel, whether to stay with it or regulate it, and how much time you have, then go through a discovery queue of your 12 best matches. A skipped title doesn't come back; you can add picks to your Favorites or Watchlist.
- **Mood from voice or a photo** (Mood tab): say how you feel, take a selfie or pick an image, and NoiReel suggests a mood on the device (TensorFlow Lite; nothing is uploaded).
- **Animations:** pages, tabs, rows and sections fade in while sliding up. They're skipped if the device has reduced motion turned on.

### Server

All routes are in [server/API.md](server/API.md).

- **Accounts:** register, log in, log out and session checks (`/auth`).
- **Browsing:** moods, mood rows, random Discovery titles, title details and search (`/moods`, `/discover`, `/titles/:id`, `/search`).
- **Mood voting:** logged-in users vote up to 3 moods per title (`/titles/:id/votes`). The mood with the most votes becomes the title's primary tag.
- **Lists:** create, read, edit (including the order of entries) and delete your own lists (`/me/lists`). They're private, and deleting an account deletes them.
- **Profile:** name, bio, pronoun, email, Greatest Of All Time, and photo uploads (`/me/profile`). Photos are saved in `server/public/avatars/` and served by Dart Frog.
- **Favorites and Watchlist:** add, remove and reorder (`/me/favorites`, `/me/watchlist`, `/me/titles/:id/favorite|watchlist`).
- **Reviews and logs:** one per user per title, saved in one go: date, rating, review, spoiler flag and mood votes (`/me/titles/:id/entry`). Ratings keep each title's average and chart up to date.
- **Pick for me:** `GET /pick` builds the discovery queue by mood, match or regulate, and time.
- **Similar titles, reviews, likes and comments:** `/titles/:id/similar`, `/titles/:id/reviews`, `/reviews/:id` (with its comments, likes and new comments) and `/comments/:id` (delete, like).
- **Catalog:** imported from TMDB. Each title's starting moods come from its genres.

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
