# Expenza v1.2.6

**Version:** `1.2.6` (build 13)

AI-Scan now opens instantly and shows you what it's doing, step by step. The home screen is calmer, and the bottom bar says what it means.

## What's new

### AI-Scan you can follow
- **No more freeze after choosing AI-Scan.** Photos used to be processed on the screen's own thread, which stalled the app for a second or two. That work now happens in the background.
- **A full-screen scan view** opens straight away, whether you share a bill into Expenza or use a trip's **Add Expense → AI-Scan Receipt**. Your bill is shown with a scan line sweeping over it.
- **Live steps that follow the real work:**
  1. **Preparing your bill**: the photo is optimised, or PDF pages are turned into pictures ("3 pages ready").
  2. **Reading the text on your phone**: a quick check that avoids uploading the picture when the text is clear.
  3. **Gemini is reading the bill**, with updates such as "Looking for the total amount…" and "Checking the bill date…".
  4. **Filling in the expense**, showing what was found, for example "₹6,400 · Accommodation › Hotel".
- When it's done, the bill gets a green check and the screen fades into the filled-in expense, ready for you to check and save.
- **Fill in manually instead** is available at any time. If Gemini can't read the bill, choose **Try again** or **Fill in manually**; the bill stays attached either way.

### Home
- The first tab is now **Trips**, matching the page title, with a new luggage icon.
- The bottom bar follows Material 3, with a highlight behind the selected tab.
- **Trip cards have more room to breathe:** a larger trip name and amount, easier-to-read dates and cities, and the expense count set apart at the bottom.

## Fixes
- AI-Scan messages now point to **Settings** (previously "Profile", which has moved).
- A bill picture that can't be loaded shows a placeholder instead of an error.

For everything that changed in v1.2.4 and v1.2.5 (new home, trip, expense and Settings screens, the new font, sharing improvements and the Gemini model update), see the [v1.2.5 release notes](https://github.com/SonuSinghRajpoot/expenza/releases/tag/v1.2.5).

## Installing

- **If you have v1.2.2 or later:** update from inside the app (**Settings → Check for updates**), or install the file below over it. Your trips, expenses and bills are kept.
- **If you have v1.2.0 or v1.2.1:** those versions need a one-time reinstall; see the v1.2.2 release notes. Export your trips' Excel and PDF reports first.

### Which file to download
- **app-arm64-v8a-release.apk**: most phones from the last few years (recommended)
- **app-armeabi-v7a-release.apk**: older 32-bit phones
- **app-x86_64-release.apk**: emulators and x86 devices

Requires Android 7.0 or later.
