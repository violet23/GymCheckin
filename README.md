# GymCheckin

A small SwiftUI iPhone app for a 7-day apartment-gym plan: day-by-day exercise checklist, per-set weight and reps logging, rest and hold timers with notifications, animated stick-figure demos, and an AI coach (Claude API) that swaps exercises, answers form questions, reviews each day (training, weight, food) and keeps a dynamic calendar up to date. Only today and tomorrow show detailed exercises.

## Run

1. Open `GymCheckin.xcodeproj` in Xcode 16 or later.
2. Target GymCheckin → Signing & Capabilities → choose your Team.
3. Pick a simulator or a connected iPhone, then press ⌘R.
4. For the AI coach: in the app, tap the gear icon and paste your Claude API key. It is stored in the device Keychain, never in the code.

## Files

| File | Purpose |
| --- | --- |
| `GymCheckinApp.swift` | App entry; asks for notification permission |
| `Model.swift` | Exercises and the 8-day plan |
| `Store.swift` | Check-in state (sets, swaps, plan adjustments) saved as JSON in UserDefaults; timers |
| `ContentView.swift` | The SwiftUI screens |
| `AI.swift` | Keychain storage for the API key, Claude Messages API client, coach prompts |
| `AIViews.swift` | Settings, ask-the-coach and adjust-day screens |
| `DailyViews.swift` | Food log with AI estimates, end-of-day review |
| `CalendarView.swift` | Month calendar, day details, schedule changes through the coach |
| `Figures.swift` | Stick-figure demos: two poses per exercise, interpolated over time and drawn on a Canvas |
