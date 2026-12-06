# 晨练打卡 GymCheckin

A small SwiftUI iPhone app for a 7-day apartment-gym plan: day-by-day exercise checklist, set tracking with a rest timer and notification, weight log, and animated stick-figure demos for every exercise.

## Run

1. Open `GymCheckin.xcodeproj` in Xcode 16 or later.
2. Target GymCheckin → Signing & Capabilities → choose your Team.
3. Pick a simulator or a connected iPhone, then press ⌘R.

## Files

| File | Purpose |
| --- | --- |
| `GymCheckinApp.swift` | App entry; asks for notification permission |
| `Model.swift` | Exercises and the 8-day plan |
| `Store.swift` | Check-in state saved as JSON in UserDefaults; rest timer |
| `ContentView.swift` | The SwiftUI screens |
| `Figures.swift` | Stick-figure demos: two poses per exercise, interpolated over time and drawn on a Canvas |
