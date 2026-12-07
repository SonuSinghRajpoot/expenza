# Expenza v1.2.8

**Version:** `1.2.8` (build 15)

Make the categories your own. A new **Categories** screen in Settings lets you add your own categories and sub-categories, turn off the ones you don't use, and give any of them your own icon. AI-Scan also shows its progress more honestly.

## What's new

### Categories (Settings → Expenses → Categories)
- **Add your own categories,** with a name and one of eight colours. For example, add "Training" with sub-categories "Venue" and "Trainer fee".
- **Add sub-categories to any category,** built-in or your own. For example, add "Metro" under Travel. Your sub-categories appear just before "Others".
- **Turn off what you don't use.** Turned-off categories and sub-categories are hidden when you add an expense, and AI-Scan won't suggest them. Everything built in starts switched on.
- **Use your own icons.** Paste SVG code for any category or sub-category, with a live preview and a **Paste from clipboard** button. Icons take on the category's colour, so simple one-colour icons work best. **Use built-in icon** switches back.
- **Delete the ones you added** from the category's ⋮ menu, or at the bottom of a sub-category's icon sheet. Built-in categories can only be turned off.
- **Your expenses are safe.** Expenses that use a category you turned off or deleted keep it, and still show it when you edit them.
- Your categories appear everywhere: the expense form, trip lists, expense details, Insights and the share sheets.
- **Reset to defaults** in the ⋮ menu turns everything back on and removes your own categories and icons.
- These settings are saved on this phone and are not included in backups.

### AI-Scan
- **One clear status line while Gemini reads your bill:** "Reading amount, date, city and category in one go". Gemini reads every field in a single request, so the screen no longer cycles through messages like "Finding the city…" that made it look like separate steps.
- For a single photo, the app first shows "Checking the text on your phone" while it reads the text itself.
- If Gemini takes longer than 8 seconds, a **"Still working…"** note appears, so a slow connection doesn't look like a freeze.

For v1.2.7 (Insights, simpler AI-Scan steps, smaller switches), see the [v1.2.7 release notes](https://github.com/SonuSinghRajpoot/expenza/releases/tag/v1.2.7).

## Installing

- **If you have v1.2.2 or later:** update from inside the app (**Settings → Check for updates**), or install the file below over it. Your trips, expenses and bills are kept.
- **If you have v1.2.0 or v1.2.1:** those versions need a one-time reinstall; see the v1.2.2 release notes. Export your trips' Excel and PDF reports first.

### Which file to download
- **app-arm64-v8a-release.apk**: most phones from the last few years (recommended)
- **app-armeabi-v7a-release.apk**: older 32-bit phones
- **app-x86_64-release.apk**: emulators and x86 devices

Requires Android 7.0 or later.
