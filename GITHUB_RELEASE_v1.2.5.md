# Expenza v1.2.5

**Version:** `1.2.5` (build 12)

A cleaner, more professional Expenza. Home, trips, expenses and settings have been redesigned in Material 3 with a new built-in font. Sharing bills into the app is quicker and reliable, PDFs are handled safely, and AI scanning uses Google's current Gemini models.

This release includes everything from v1.2.4, so if you skipped it you get both in one update.

## What's new

### Home: My trips
- **Money first.** A summary card shows what you've spent on active trips and how much is awaiting reimbursement on submitted trips.
- **Active · Submitted · Settled tabs** with counts replace the nested, collapsible panels.
- **One colour per status everywhere:** blue for active, amber for submitted, green for settled.
- **Cleaner trip cards:** name and total, compact dates with the number of days, cities, the number of expenses and how many still need a bill.
- The **New trip** button shrinks to **+** while you scroll and never covers the last card. With no trips yet, a helpful empty state offers **Create your first trip**.

### Trip screen
- A large trip title with its status, dates and cities.
- **The main actions are buttons you can see.** Active trips show **Export** and **Submit trip**, submitted trips **Export** and **Mark settled**, and settled trips **Export**. Every status change asks you to confirm first.
- A summary of **Spent**, **Advances** (with **Add** on active trips) and **Due to you** or **You owe**.
- **"N expenses without bill"** in amber: tap it to see only those expenses.
- **Expenses are grouped by day.** Each row shows the location on one line and your remark on the next. A small grey picture icon means a bill is attached, and a fanned stack means several. An amber **No bill** tag marks the ones that still need one.
- Drag to reorder still works on active trips. Advances have their own section.
- **Export** offers an Excel or PDF report and warns you if your profile is missing details the report needs, with a shortcut to complete it.
- **Reopen** a submitted or settled trip and you stay on it.
- **Edit trip, Change status and Delete** are in the ⋮ menu.
- **New / Edit Trip** is a simple panel: **trip name** and **trip dates**, with an option for "End date not decided yet". You no longer type cities here: they're picked up automatically from your expenses, which offer every Indian city.
- Changing a trip's dates so that existing expenses would fall outside them is blocked, with a clear message.
- The trip's **Add Expense** button opens a panel with **AI-Scan Receipt** and **Manual Entry**.

### Expense details
- Category icon, sub-category and a large amount at the top.
- **Date** (or the stay's dates and nights), **Route** and **People** in one tidy card.
- The **Report remark** that is printed next to the expense in your Excel and PDF reports.
- **Bills** as thumbnails. Tap one to view it full screen, swipe between bills and pinch to zoom. PDFs open in your PDF viewer.
- Clear warnings when there's **no bill attached** (with **Add bill**) or when a bill file is **no longer on the phone**.
- A big **Edit expense** button. **Delete** is in the ⋮ menu and asks first.
- On submitted or settled trips the expense is read-only, with a note to reopen the trip to change it.

### Add / edit expense
- A large **₹ Amount** at the top, in Indian format (₹1,23,456.50).
- **Category chips** with icons instead of dropdowns, each on one compact row that scrolls sideways. The chosen chip (including one picked by AI) scrolls into view.
- **Date** uses Android's standard picker. Multi-day expenses get a date-range picker with **Save at the bottom**; accommodation shows **Check-in → Check-out** with the number of nights.
- A **Pax** stepper with big − / + buttons.
- **Scan · Gallery · PDF** buttons for bills. Gallery can add several photos at once.
- **Cancel** and **Save Expense** side by side. Leaving with unsaved changes asks **"Discard changes?"**.

### Settings (was Accounts)
- The second tab is now **Settings**. It starts with your profile card, which tells you whether your details are ready for reports.
- Clear groups: **General** (theme, app lock), **AI scanning**, **Reports** (PDF page limit), **Data** (backup and restore) and **About** (updates, version, licences).
- The **theme picker** follows Material 3: pick an option, then **OK** to apply or **Cancel** to keep the current one.
- **New Profile page** with official details, contact, bank account and UPI. The account number stays hidden until you tap to show it. You can choose or remove a profile photo.
- **Editing your profile opens a full page** with Cancel and Save at the bottom. It checks IFSC, email, UPI ID, phone and account number as you type, and asks before discarding changes.
- **Backup & restore page with an honest status.** It shows when your data last reached phone storage. If a backup couldn't be saved, it says so and offers **Allow access and back up**. Backups only in the app's private folder no longer count, because they're deleted with the app.

### Sharing bills into Expenza
- **Share panel.** Share a photo or PDF to Expenza and choose **AI-Scan Receipt**, **Add to Existing Expense** or **Manual Entry**.
- **Add to Existing Expense** opens the expense you pick with the new bills added, so you can check it first. **Save** keeps them; **Cancel** leaves the expense unchanged.
- **Easier to find the right expense.** The list is grouped by date and shows each expense's category icon, amount and whether it already has a bill. A **Filters** panel narrows it by category and sub-category, or shows expenses without a bill first.
- **Every page of a PDF becomes a picture** of the bill, whichever way you add it.

### PDF page limit
- PDFs with more pages than your limit (5 by default) ask first: **Cancel upload** or **Continue anyway**. Pages are converted one by one with a progress bar and a Cancel button.
- Change the limit in **Settings → Reports**.

### New look throughout
- **New built-in font**, Google Sans Flex, on every screen and in PDF reports. It's part of the app, so text looks right even offline and nothing is downloaded.
- Rounded, consistent Material 3 dialogs and bottom panels, and neutral, floating messages.
- Gemini settings opens full screen.

## Fixes
- **AI scanning works again.** Google retired the Gemini models Expenza used. The new default is **gemini-3.8-flash**, and a saved retired model is switched over automatically.
- **Sharing works on the first try**, even when Android had put Expenza to sleep. Previously the first share could be silently lost.
- **The PDF report summary is never cut off.** With many categories, the table, Grand Total and charts continue on the next page.
- The home summary card no longer overflows with large text.
- The amount field no longer accepts values like "1.2.3", which could make saving fail.
- The Save button is never hidden behind the phone's navigation bar.
- Selected category chips and their icons are clearly readable.
- Fewer interruptions: no permission prompts when the app opens. File access is explained before Android asks, and notification permission is asked after your first export.
- The export notification has a proper status-bar icon and no longer makes a sound.
- Expense notes and details are readable in dark mode.
- Better support for TalkBack and large text.

## Installing

- **If you have v1.2.2 or later:** update from inside the app (**Settings → Check for updates**), or install the file below over it. Your trips, expenses and bills are kept.
- **If you have v1.2.0 or v1.2.1:** those versions need a one-time reinstall; see the v1.2.2 release notes. Export your trips' Excel and PDF reports first.

### Which file to download
- **app-arm64-v8a-release.apk**: most phones from the last few years (recommended)
- **app-armeabi-v7a-release.apk**: older 32-bit phones
- **app-x86_64-release.apk**: emulators and x86 devices

Requires Android 7.0 or later.
