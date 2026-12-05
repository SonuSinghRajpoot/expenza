# Expenza 1.2.2 — Device testing checklist

Build under test: **Expenza Debug** (separate app next to your real Expenza; app id `…field_expense_manager.debug`).
It is labelled **version 1.1.9** on purpose, so the update check finds GitHub's v1.2.0 and the update flow can be tested.
Debug builds run slower than release builds. Judge behaviour, not speed.

---

## 0. Setup (once)
- [ ] Open **Expenza Debug**. Allow the permissions it asks for.
- [ ] Profile → Gemini: check an API key is present. It may be restored automatically from your real app's backup; if not, add one.
- [ ] Create a trip, set it **Active**, and add cities like **Delhi, Mumbai, Bangalore**. After adding, "Bangalore" should show as **Bengaluru** (CTY-2).
- [ ] Keep handy: a flight ticket PDF, a train ticket, a restaurant bill photo, a hotel bill PDF with 3+ pages, a software invoice (Microsoft 365, Google Workspace, Adobe…), and a PDF someone sent you on WhatsApp.

> Avoid editing your profile or Gemini keys in the debug app. Both apps write the same account backup file in `Documents/Expenza`.

---

## A. Sharing a file into the app (your bug "a")
In the Android share sheet, always pick **Expenza Debug**.

| # | Steps | Expected | ✔ |
|---|---|---|---|
| A1 | Close the app fully (swipe it away in Recents). Share a PDF to it. | The **first** share opens the Add Expense options (or the trip picker if there are several active trips). Repeat 3 times; it should work every time. (SHR-1/2) | [ ] |
| A2 | With the app in the background, share a PDF. | The Add Expense options open. | [ ] |
| A3 | Choose **AI-Scan Receipt** after sharing. | The form opens **straight away**, then a spinner shows while the PDF is converted and analysed. (SHR-3) | [ ] |
| A4 | Share a PDF **from WhatsApp**. | AI scan works. Evidence shows page image(s), not a broken file. (SHR-6) | [ ] |
| A5 | Share, finish or cancel, then swipe the app away and reopen it **from Recents**. | No old share pops up again. (SHR-4) | [ ] |
| A6 | Share two files quickly one after the other. | The dialogs appear **one after another**, not stacked on top of each other. (SHR-4) | [ ] |
| A7 | Turn **App Lock on** (Profile). Close the app fully, then share a PDF. | The fingerprint/PIN prompt appears first; the share dialog appears **after** unlocking. | [ ] |
| A8 | Same as A7, but cancel the fingerprint prompt, then tap **Unlock Expenza**. | The share dialog appears after unlocking. | [ ] |
| A9 | Fresh launch of the app via a share (app fully closed). | **No** permission prompts this time, only the share flow. Open the app normally later: any remaining permission prompt appears then, after unlock. (SHR-5) | [ ] |
| A10 | Close the app fully and share. Watch the AI-Scan option. | It may show **"Checking Gemini key…"** with a small spinner for a moment, then become active. The buttons below don't jump. (SHR-7) | [ ] |
| A11 | Set all trips to non-Active, then share. | Message: "No active trips found to add expense to." | [ ] |

## B. Cities (your bug "b")
| # | Steps | Expected | ✔ |
|---|---|---|---|
| B1 | AI-scan a **flight ticket**. | From/To are **city names** (e.g. Delhi → Mumbai), never "IGI Airport" or "Terminal 1D". (CTY-1/3) | [ ] |
| B2 | AI-scan a **train ticket** (station codes like NDLS, CSMT). | From/To are the cities (Delhi, Mumbai). | [ ] |
| B3 | AI-scan a **restaurant bill** that has a full address. | The City field shows just the city, or is **empty** with a hint like *AI read "Sector 18" – not a recognised city. Please pick one.* | [ ] |
| B4 | Tap the City field. | The list is a **short scrolling panel**, not full screen. Trip cities come first. Typing filters the list. | [ ] |
| B5 | Type **Bombay** in City and save. Open the expense. | Saved as **Mumbai**. | [ ] |
| B6 | Type an unlisted town (e.g. **Jaitpur**) and save. | A dialog asks **"Use anyway?"**. **Change** returns to the form; **Use anyway** saves it as typed. (CTY-4) | [ ] |
| B7 | Add the same expense twice: once with city "New Delhi", once with "Delhi" (same head, sub-head, amount and date). | The second save shows the **Duplicate Expense?** warning. (CTY-4) | [ ] |
| B8 | After a few AI scans, open Edit Trip. | The trip's city list contains **no junk values** (no airports, areas or PIN codes). (CTY-2) | [ ] |

## C. Remarks (your bug "c")
| # | Steps | Expected | ✔ |
|---|---|---|---|
| C1 | AI-scan the **same bill 3 times** (cancel the form each time). | The Notes text has the **same format** every time, e.g. "Delhi to Mumbai flight ticket for 1 person". (RMK-1/3) | [ ] |
| C2 | In a new expense, change the sub-head, cities or Pax. | Notes **update automatically**; the helper text says "Filled automatically from the details above". (RMK-5) | [ ] |
| C3 | Type your own notes, then change the sub-head. | Your notes are **kept**. Clear the notes, change a field: the auto remark comes back. | [ ] |
| C4 | Edit an older expense that has hand-written notes. | Notes are **not** overwritten. | [ ] |
| C5 | AI-scan a **hotel bill with 3+ pages** where the total is on page 3. | Amount = the final total from the later page. (RMK-2) | [ ] |
| C6 | Check remark formats: Cab within one city / Hotel / Lunch / Event fee. | "Cab in Pune for 2 persons" / "Hotel stay in Jaipur for 2 persons" / "Lunch in Pune for 3 persons" / "Event Fee in Delhi". | [ ] |

## D. Form
| # | Steps | Expected | ✔ |
|---|---|---|---|
| D1 | Share a **food bill** and use AI scan (AI picks e.g. Food → Lunch). Tap **Save**. | Saves without a false **"Required"** on Sub Head. (GEN-2) | [ ] |
| D2 | AI result where the sub-head doesn't fit the head. | Sub Head is empty and must be picked; the remark doesn't mention a wrong sub-head. (RMK-3) | [ ] |

## E. New: Subscription head
| # | Steps | Expected | ✔ |
|---|---|---|---|
| E1 | Add Expense → **Subscription** → **Software / App**. | The form shows **City (Optional)** and no Pax field. Saving with an empty city works. | [ ] |
| E2 | Look at the notes and the trip list row. | Notes say "Software / App subscription". The row shows no stray "•" for the empty city. | [ ] |
| E3 | AI-scan a Microsoft 365 / Google Workspace / Adobe invoice. | Head = **Subscription**, Sub Head = **Software / App**. | [ ] |
| E4 | Export the trip as PDF and Excel. | Subscription appears in the summaries (teal bar in the PDF). | [ ] |

## F. New: Icons
| # | Steps | Expected | ✔ |
|---|---|---|---|
| F1 | Add Expense dialog: tap each head and look at the sub-heads. | All icons are the same outlined style. Bike = motorbike, Flight = plane, Hotel = service bell, Event Fee = ticket, Event head = calendar. | [ ] |
| F2 | An "Others" expense in the trip list. | Shows its head's icon (e.g. luggage for Travel), not "⋯". | [ ] |

## G. New: App updates from GitHub
| # | Steps | Expected | ✔ |
|---|---|---|---|
| G1 | Open the app normally (from the launcher) and wait ~5 seconds on the main screen. | An **"Update available"** dialog appears for **v1.2.0**, showing release notes, file name and size. | [ ] |
| G1b | Tap **Later**, swipe the app away in Recents, and open it again. | The dialog appears again: the check runs on **every launch**. | [ ] |
| G1c | Swipe the app away, then **share a PDF** to Expenza Debug. Finish or cancel the share. | **No** update dialog during or after that share. (Launches that come from a share skip the check.) | [ ] |
| G1d | With the app in the background, share a PDF to it. | The share flow is never interrupted by the update dialog. | [ ] |
| G2 | Tap **Later**. Then go to **Profile → App Updates → Check for updates**. | The dialog appears again (manual checks always run). | [ ] |
| G3 | Tap **Update**. | A progress bar downloads `app-arm64-v8a-release.apk` (~46 MB). Android may ask you to allow **"Install unknown apps"** for Expenza Debug. Then the Android installer opens. **Tap Cancel in the installer.** (Installing would target your real app, and Android blocks it anyway, because v1.2.0 is older than your 1.2.1.) | [ ] |
| G3a | With **at least one Active trip**, tap **Update** in the update dialog. | A **"Back up your reports first"** warning lists your active trips with when their Excel/PDF were last saved, and offers **Generate reports**, **Update without backup** and **Cancel**. | [ ] |
| G3b | Tap **Generate reports**. | A progress bar counts the files; then "Saved N files to Internal storage › Expenza". Check that the `.xlsx` and `.pdf` files exist in that folder. **Continue update** then starts the download. | [ ] |
| G3c | Set all trips to submitted (none Active), with at least one submitted trip that has never been exported. Tap **Update**. | The warning says there are no active trips and lists only the submitted trips **missing** an Excel or PDF report. | [ ] |
| G3d | Same as G3c, but every submitted trip already has both reports. Tap **Update**. | No warning; the download starts straight away. | [ ] |
| G3e | In the warning, tap **Cancel**. | Back to the update dialog; nothing is downloaded. | [ ] |
| G4 | Check for updates again → **Skip version**. Swipe the app away and reopen it. | No automatic dialog for v1.2.0 on any launch. A manual check still shows it. | [ ] |
| G5 | Turn on airplane mode → Check for updates. | Message: "Could not reach GitHub. Check your internet connection." | [ ] |

## H. Quick regression
- [ ] Add, edit and delete expenses normally (manual entry, camera scan, gallery, PDF upload).
- [ ] Trip PDF and Excel exports open and look right.
- [ ] App Lock on/off still works; your **real Expenza** app is unchanged.

---
Report any failure with its **ID** (e.g. "B3 failed"), what you shared or scanned, and a screenshot.

---

## J. Next version: share sheet, PDF page limit, reliable sharing
Test with **Expenza Debug** (labelled 1.2.3). A 7-page test PDF is in **Download/expenza_test_7pages.pdf** on the phone.

| # | Steps | Expected | ✔ |
|---|---|---|---|
| J1 | Share any file to Expenza Debug. | A **bottom sheet** opens with exactly three options: **AI-Scan Receipt**, **Add to Existing Expense**, **Manual Entry**. If you have several active trips, a "Choose a trip" sheet comes first. | [ ] |
| J2 | Share a photo → **Manual Entry**. | The Add Expense screen opens with the photo under Evidence and no AI analysis. | [ ] |
| J3 | Share a 1–3 page PDF → **Manual Entry**. | Each page is added as an **image** (no PDF tile). | [ ] |
| J4 | Share a PDF → **AI-Scan Receipt**. | Pages are converted, the form opens and is filled in by AI. | [ ] |
| J5 | Share a photo or PDF → **Add to Existing Expense** → pick an expense. | "Added N images to …" appears; tap **Open**: the new images are in that expense's Evidence. | [ ] |
| J6 | **Add to Existing Expense** in a trip with no expenses. | The sheet says the trip has no expenses yet; nothing is changed. | [ ] |
| J7 | Turn on airplane mode, then share. | AI-Scan Receipt is greyed out with "You're offline"; the other two options work. | [ ] |
| J8 | Share **expenza_test_7pages.pdf** (7 pages; default limit 5). | **"Large PDF"** warning: the file has 7 pages, explains the limit, offers **Cancel upload** and **Continue anyway (7 pages)**. | [ ] |
| J9 | In J8 tap **Cancel upload**. | Nothing is added; no form opens. | [ ] |
| J10 | In J8 tap **Continue anyway**. | A progress dialog counts "Page 1 of 7"…; all 7 pages are added as images. **Cancel** during conversion stops it and adds nothing. | [ ] |
| J11 | Profile → **PDF Attachments → Max pages per PDF**: set to 10. Share the 7-page PDF again. | No warning; all 7 pages are added. The value stays after closing the app. Range is 1–50. | [ ] |
| J12 | In an expense form: Evidence → **Upload PDF Document** → pick the 7-page PDF (limit back at 5). | The same Large PDF warning and page-by-page conversion as when sharing. | [ ] |
| J13 | Trip → **AI Scan** → Upload PDF Document with the 7-page PDF. | The same warning; Cancel returns without scanning. | [ ] |
| J14 | **Sleeping app:** use Expenza Debug, go Home, then leave it unused for a while or open many other apps so Android puts it to sleep. Then share a PDF to it. | The share sheet appears on the **first** share, every time. | [ ] |
| J16 | Open a trip → tap **Add Expense**. | A bottom sheet with only **AI-Scan Receipt** and **Manual Entry** (no "Add to Existing Expense"). **Manual Entry** opens the Add Expense form; **AI-Scan Receipt** asks for Camera / Gallery / PDF as before. | [ ] |
| J15 | With **App Lock** on, share while the app is asleep. | Unlock first, then the share sheet appears. | [ ] |

## K. Expense form improvements
Open a trip → **Add Expense** → **Manual Entry** (and also edit an existing expense).

| # | Steps | Expected | ✔ |
|---|---|---|---|
| K1 | Look at the bottom of the form, with gesture navigation and with 3-button navigation. | The **Save Expense** button sits fully above the system navigation bar, never behind it. | [ ] |
| K2 | Look at the bottom bar and the top-left corner. | **Cancel** (outlined) and **Save Expense** (filled) side by side; a **✕** close button at the top left. Cancel behaves like ✕. | [ ] |
| K3 | Open the form and press Back / ✕ without changing anything. | The form closes immediately. | [ ] |
| K4 | Change any field (amount, head, date, notes, add a photo), then press Back, swipe back or tap ✕. | **"Discard changes?"**: **Keep editing** stays; **Discard** closes without saving. | [ ] |
| K5 | Save or delete an expense. | Closes normally, with no discard prompt. | [ ] |
| K6 | Choose Travel, Food or Accommodation. | **Pax** is its own row with big **−** and **+** buttons; − is disabled at 1; you can also type a number. | [ ] |
| K7 | In Amount try typing `1.2.3` or `10.555`. | Only one decimal point and two decimals are accepted (e.g. `10.55`). Save with `0` → "Amount must be more than 0". | [ ] |
| K8 | Tap Amount and use the keyboard's **Next** key. | It moves to Pax (when shown), then Notes; Notes shows **Done**. | [ ] |
| K9 | Rotate the phone to landscape (or use large text). | Head, Sub Head and City fields fill the width, and their menus line up with the fields. | [ ] |
| K10 | Turn on **TalkBack** and touch a bill thumbnail and its red ✕. | It reads "Bill image 1 of 2. Tap to view" and "Remove bill 1 of 2". The ✕ is easy to hit. | [ ] |

## L. Expense form redesign
Open a trip → **Add Expense** → **Manual Entry**, and also edit an existing expense.

| # | Steps | Expected | ✔ |
|---|---|---|---|
| L1 | Open a new manual expense. | Sections in order: **Amount · Category · When & where · Notes · Evidence**. The keyboard opens on the large **₹ Amount** field. | [ ] |
| L2 | Type `123456.5` in Amount. | The helper under the field shows **₹1,23,456.50**. | [ ] |
| L3 | Look at Category. | Six head chips with icons (Travel … Subscription). Tapping one shows its sub-head chips with icons; only one can be selected. | [ ] |
| L4 | Tap Save without picking a sub-head. | "Choose a sub-head" appears under the chips. | [ ] |
| L5 | Tap the **Date** field. | Android's standard date picker; dates outside the trip are greyed out; the pencil icon lets you type the date. | [ ] |
| L6 | Turn on **Spans multiple days**, then tap the field. | A date-range picker; the field shows "start → end" and "N days". Turning the switch off goes back to one date. | [ ] |
| L7 | Choose **Accommodation**. | No switch; the field is **Check-in → Check-out** with "N nights", using the range picker. | [ ] |
| L8 | Evidence with no bills yet. | "Add a photo or PDF of the bill." and three buttons: **Scan · Gallery · PDF**. | [ ] |
| L9 | Add 3 images (Scan, Gallery and a PDF). | Larger thumbnails in a scrolling strip, each with a page badge (1/3, 2/3, 3/3) and a red ✕; tap opens the viewer. | [ ] |
| L10 | **Gallery** → pick several photos at once. | All are added. **PDF** follows the page limit (section J). | [ ] |
| L11 | Edit an older expense with different start and end dates. | It opens with the multi-day range shown; saving keeps both dates. | [ ] |
| L12 | AI-Scan a hotel bill (via share or the trip's Add Expense). | Head chip = Accommodation, the range is filled from the bill, and the amount is not autofocused. | [ ] |

## M. Add to Existing Expense: review before saving
| # | Steps | Expected | ✔ |
|---|---|---|---|
| M1 | Share a photo or PDF → **Add to Existing Expense** → pick an expense. | It opens in **Edit Expense** with the new bills in Evidence (no extra note). | [ ] |
| M2 | Tap **Save Expense**. | Closes; "Added N bills to …"; opening the expense again shows the bills. | [ ] |
| M3 | Repeat M1, then tap **✕** (or Back) without changing anything. | Closes at once; "Cancelled. … was not changed."; the expense has only its old bills. | [ ] |
| M4 | Repeat M1, change the amount, then tap ✕. | "Discard changes?"; **Discard** leaves the expense unchanged. | [ ] |

## N. "Add to which expense?" list
Share a file → **Add to Existing Expense** (use a trip with several expenses).

| # | Steps | Expected | ✔ |
|---|---|---|---|
| N1 | Look at the list. | Grouped under date headings (Today / Yesterday / date), newest first. Each row: coloured category icon, sub-head as title, bold ₹ amount on the right, city and remark on one line, and **No bill** or 📎 count. | [ ] |
| N2 | Drag the sheet up / down. | Opens at about 3/4 height; drags to almost full screen or smaller. | [ ] |
| N3 | Tap **Filters**. | A pane opens with Category chips (with counts) for the categories in this trip. Closed by default. | [ ] |
| N4 | Pick a category, then a sub-category. | The list narrows; the button shows **Filters (n)**; **Clear filters** resets. | [ ] |
| N5 | Turn on **Show expenses without a bill first**. | A "Without a bill" group appears at the top. | [ ] |
| N6 | Tap a row. | That expense opens in edit mode with the shared bills added (section M). | [ ] |

## O. New / Edit Trip sheet
| # | Steps | Expected | ✔ |
|---|---|---|---|
| O1 | Expenses tab → add a trip. | A **bottom sheet** (not a dialog): **Trip name**, **Trip dates**, "End date not decided yet", and **Cancel / Create Trip**. No city field. | [ ] |
| O2 | Tap **Create Trip** with an empty name. | "Enter a trip name". | [ ] |
| O3 | Tap **Trip dates**. | Android's date-range picker; the field shows "start → end" and "N days". | [ ] |
| O4 | Turn on **End date not decided yet**. | The field shows "From …"; tapping it picks only a start date. The trip saves with no end date. | [ ] |
| O5 | Add an expense in a new trip and choose a city. | The city list still offers all Indian cities; after saving, the trip card shows that city. | [ ] |
| O6 | Open a trip with expenses → ⋮ → **Edit Trip**; move the start date after an expense. Save. | A message: "N expenses are outside these dates (…)". Nothing is saved until the dates include them. | [ ] |
| O7 | Edit a trip and save valid dates. | Name and dates update; its cities are unchanged. | [ ] |

## P. Date range picker
| # | Steps | Expected | ✔ |
|---|---|---|---|
| P1 | New Trip → tap **Trip dates** (also: expense with "Spans multiple days", or Accommodation). | A bottom sheet with a scrolling calendar; **Cancel** and **Save** at the bottom. | [ ] |
| P2 | Tap a start day, then an end day. | Both are circled, the days between are shaded, and the top line shows "start → end · N days". | [ ] |
| P3 | Tap one day and Save. | A single-day range is saved. | [ ] |
| P4 | Look at days outside the allowed dates (outside the trip, for expenses). | Greyed out and can't be tapped. | [ ] |

## Q. Material 3 consistency (dialogs, sheets, snackbars, notifications, permissions, settings)
| # | Steps | Expected | ✔ |
|---|---|---|---|
| Q1 | Open any confirmation (delete an expense, delete a trip, reopen trip, discard changes). | Rounded dialog (larger corners), sentence-case title ("Delete expense?"), buttons as text on the right; **Delete** in red text. | [ ] |
| Q2 | Trigger any message (save an expense, cancel a share, export). | Snackbar floats above the bottom with a dark neutral background in light mode (no red/orange/green), light background in dark mode. Errors have a ✕ to close. | [ ] |
| Q3 | Trip → ⋮ → **Update status**; Trip → **Add advance**; tap an advance. | All open as bottom sheets with a drag handle; the advance form stays above the keyboard. | [ ] |
| Q4 | Profile → **Gemini AI** → edit. | Opens full screen with ✕, title "Gemini settings" and the two tabs; adding a key shows **Cancel / Save key** at the bottom. | [ ] |
| Q5 | AI-scan a bill. | A small dialog "Reading the bill with AI…" with a spinner; Back can't close it. | [ ] |
| Q6 | Fresh install / clear data, open the app. | **No** permission prompts at launch. | [ ] |
| Q7 | Export a PDF the first time. | First a short explanation "Save reports to your files?" (Not now / Continue), then Android's settings page only if you tap Continue. Android 13+: the notification permission is asked right after this first export. | [ ] |
| Q8 | Look at the export notification. | Status-bar icon is a white receipt (not a blank square); title "PDF report ready"; no sound; tap opens the file. In Android settings the channel is called "Report exports". | [ ] |
| Q9 | Profile screen. | Section headings in blue sentence case (Appearance, Security & privacy, PDF attachments, App updates, Backup…). The **App lock** row toggles when tapping anywhere on it. The non-working "LOG OUT" button is gone. | [ ] |
