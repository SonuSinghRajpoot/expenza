# Expenza v1.2.9

**Version:** `1.2.9` (build 16)

AI-Scan is faster, and you can now choose which Gemini model reads your bills. Trip lists work the way you'd expect from a modern Android app, with swipe, select, search and Undo. And Expenza no longer asks for access to all your files.

## What's new

### AI-Scan
- **Faster scans.** Each bill is now read in a single request, several pages are prepared at the same time, and the waiting built into the screen is gone. In our tests a 2-page bill took about 4.5 seconds with the new default model. Your times depend on the bill, the model and your connection.
- **Choose any Gemini model.** Settings → Gemini → AI Model now loads the available models live from Google. Some may need a paid key, so use **Test Connection** after choosing one.
- **Choose the thinking level.** Lower levels are usually faster; higher ones can help with complicated bills. The suggested level is marked, and your choice is remembered for each model.
- **New default model: Gemini Helium,** with low thinking. If you were using Gemini 3.8 Flash or Gemini 4 Hydrogen, the app switches you to Helium once. You can switch back in Settings, and your choice is kept.
- **Clear reasons when a scan fails,** such as no internet, Gemini's usage limit or a problem with your key. A brief connection drop is retried automatically.

### Trips and expenses
- **Swipe an expense left or right to delete it.**
- **Undo instead of "Are you sure?"** Deleting an expense or an advance happens at once, with an Undo button for 5 seconds. Deleting a whole trip still asks first.
- **Select several expenses** by tapping their category icons, then move them to another active trip or delete them together. Undo works for both.
- **Search** all trips and expenses from the Trips screen, or just one trip from inside it. Search by category, city, notes, amount, date or trip name.
- **Long-press and drag** still changes the order of expenses.
- **Add expense** now opens one menu: Scan bill, Upload PDF or Enter manually.

### Look and feel
- **Wallpaper colours** (Settings, Android 12 or later): Expenza can take its accent colour from your wallpaper. It's off to start with.
- A new launch screen on Android 12 or later, clearer outlined icons, and light vibration when you use switches, drag an expense or finish a scan.

### Privacy and permissions
- **No more "All files access".** Expenza also no longer asks for the camera or for your photos and media. You choose photos with Android's own picker, and scan with Google's document scanner.
- On Android 10 or earlier, Expenza may still ask for storage access to save reports and backups.

### Fixed
- Tapping the notification after exporting a report now opens the report.

## Good to know when you update
- **New reports are saved in Download → Expenza.** Reports already in the old Expenza folder stay where they are.
- **If you reinstall Expenza or change phones,** Android may not let the app find an older backup by itself. Tap **Restore from backup** and choose the file yourself, usually in Documents → Expenza.
- **You may see a backup named "(2)".** Expenza makes a new copy when Android won't let it replace one made by an earlier installation.

For v1.2.8 (your own categories, sub-categories and icons), see the [v1.2.8 release notes](https://github.com/SonuSinghRajpoot/expenza/releases/tag/v1.2.8).

## Installing

- **If you have v1.2.2 or later:** update from inside the app (**Settings → Check for updates**), or install the file below over it. Your trips, expenses and bills are kept.
- **If you have v1.2.0 or v1.2.1:** those versions need a one-time reinstall; see the [v1.2.2 release notes](https://github.com/SonuSinghRajpoot/expenza/releases/tag/v1.2.2). Export your trips' Excel and PDF reports first.

### Which file to download
- **app-arm64-v8a-release.apk**: most phones from the last few years (recommended)
- **app-armeabi-v7a-release.apk**: older 32-bit phones
- **app-x86_64-release.apk**: emulators and x86 devices

Requires Android 7.0 or later.
