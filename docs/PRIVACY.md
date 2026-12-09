# Privacy

AIBar is a thin native shell around the assistants' own websites.

- **No servers, analytics or telemetry.** AIBar makes no network requests of its own. The
  only traffic is the web pages you open, sent directly to those services.
- **No API keys or passwords are handled by AIBar.** You sign in on each service's own page;
  credentials go straight to that service.
- **Local storage only.** Each account's cookies, local storage and cache live in a
  separate WebKit data store on your Mac. Account names and order are kept in
  `UserDefaults` (`~/Library/Preferences/app.aibar.AIBar.plist`).
- **Removing an account** in Settings deletes its WebKit data store.
- **Microphone and camera** are requested only when a site asks for them (for example,
  voice mode), using the standard macOS permission prompt.
- **Downloads** are saved to `~/Downloads`.

Your use of ChatGPT, Claude, Gemini, Perplexity or any other site is governed by that
service's own privacy policy.
