# Luma

## Platform

Native macOS 26+ for Apple Silicon. SwiftUI, AppKit, SwiftData and AVFoundation. Offline, free, no accounts or services.

## Purpose and users

Mac owners want to preview and apply personal videos to one or more desktops and optionally try native lock screen playback. Frequent controls belong in the menu bar. The application should keep working when the main window closes. Protect the current wallpaper, user media and battery. Never emulate authentication.

## Product decisions

The primary workflow is choosing a video, seeing the result and setting the destination. Library and preview are content-first. Settings, failures and recovery use conventional Mac controls. Only show features backed by working local data. Experimental changes need a target-specific explanation, consent and a way back. Prefer system accessibility settings, text styles, keyboard navigation and localized labels.
