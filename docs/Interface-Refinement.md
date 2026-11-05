# Interface refinement

Smartify keeps its black, platinum and cool-white palette, concise English and grouped controls. Welcome shows a slowly rotating silver galaxy, Smartify wordmark, credits Tianji Li, Ken Su and Raul Ng Tang, and plain Continue with an arrow.

Automatic Welcome lasts 2.5 seconds; native screen readers suspend dismissal. Settings → Show welcome preserves state. Native replay waits for Continue; Web replay keeps its timer and pauses on keyboard focus. Reduced motion leaves the galaxy still; Android follows system animation duration.

Native apps start with real bracelet transport. Demo mode, Find signal and Bracelet model require iOS Debug `--developer-tools` or Android debuggable `developer_tools=true`. Tests can request `--simulate-bracelet` on iOS, or `simulate_bracelet=true` alongside Android developer tools. Android discards persisted Demo mode at startup.

Web is named Smartify and remains simulated, labeled in device details and results. `?developer=1` reveals Demo tools, Simulate alert and Bracelet model.

Controls pair icons with readable or spoken names. Settings → Voice control provides setup for iPhone Accessibility → Voice Control or Android Accessibility → Voice Access. Users enable these system services themselves.

Passed checks: 46 Web, six Python, 38 XCTest and 16 Swift Testing tests; three final iOS developer-access/simulation-isolation/signal checks, four earlier UI tests and two Welcome reruns; 21 Android unit tests and all 12 final UI tests. Android build and lint passed.

Physical voice commands and sustained frame-rate benchmarks remain untested. The signed iPhone build passed; wireless installation failed with a connection reset. Physical-device verification remains pending.
