# Expenza v1.2.4

**Version:** `1.2.4` (build 11)

Sharing bills into Expenza is quicker and works every time, PDFs are handled safely, and the app has a cleaner, modern Material 3 design throughout.

## What's new

### Sharing bills into Expenza
- **New share panel.** Share a photo or PDF to Expenza and choose **AI-Scan Receipt**, **Add to Existing Expense** or **Manual Entry**.
- **Add to Existing Expense** opens the expense you pick with the new bills added, so you can check it first. **Save** keeps them; **Cancel** leaves the expense unchanged.
- **Easier to find the right expense.** The list is grouped by date and shows each expense's category icon, amount and whether it already has a bill. A **Filters** panel narrows it by category and sub-category, or shows expenses without a bill first.
- **Every page of a PDF becomes a picture** of the bill, whichever way you add it.

### PDF page limit
- PDFs with more pages than your limit (5 by default) ask first: **Cancel upload** or **Continue anyway**. Pages are converted one by one with a progress bar and a Cancel button.
- Change the limit in **Profile → PDF attachments**.

### Redesigned Add Expense screen
- A large **₹ Amount** at the top, shown in Indian format (₹1,23,456.50).
- **Category chips** with icons instead of dropdowns.
- **Date** uses Android's standard picker. For multi-day expenses, a date-range picker with **Save at the bottom**; for accommodation, **Check-in → Check-out** with the number of nights.
- A **Pax** stepper with big − / + buttons.
- **Scan · Gallery · PDF** buttons for bills; Gallery can add several photos at once.
- **Cancel** and **Save Expense** side by side. Leaving with unsaved changes asks **"Discard changes?"**.

### Trips
- **New / Edit Trip** is now a simple panel: **trip name** and **trip dates**, with an option for "End date not decided yet". You no longer type cities here. They're picked up automatically from your expenses, which offer every Indian city.
- Changing a trip's dates so that existing expenses would fall outside them is blocked, with a clear message.
- A trip's **Add Expense** button opens a panel with **AI-Scan Receipt** and **Manual Entry**.

### Modern Material 3 look
- Rounded, consistent dialogs and bottom panels; neutral, floating messages.
- Gemini settings opens full screen.
- Profile has clearer section headings, and the **App lock** row can be tapped anywhere.

## Fixes
- **Sharing works on the first try**, even when Android had put Expenza to sleep. Previously the first share could be silently lost.
- **The PDF report summary is never cut off.** With many categories, the table, Grand Total and charts continue on the next page.
- The amount field no longer accepts values like "1.2.3", which could make saving fail.
- The Save button is never hidden behind the phone's navigation bar.
- Selected category chips and their icons are clearly readable.
- Fewer interruptions: no permission prompts when the app opens. File access is explained before Android asks, and notification permission is asked after your first export.
- The export notification has a proper status-bar icon and no longer makes a sound.
- Better support for TalkBack and large text on the Add Expense screen.

## Installing

- **If you have v1.2.2 or later:** update from inside the app (**Profile → App updates → Check for updates**), or install the file below over it. Your trips, expenses and bills are kept.
- **If you have v1.2.0 or v1.2.1:** those versions need a one-time reinstall; see the v1.2.2 release notes. Export your trips' Excel and PDF reports first.

### Which file to download
- **app-arm64-v8a-release.apk**: most phones from the last few years (recommended)
- **app-armeabi-v7a-release.apk**: older 32-bit phones
- **app-x86_64-release.apk**: emulators and x86 devices

Requires Android 7.0 or later.
