# AutoOfficeDaemon_macOS

A small menu bar app that makes a Mac's display show up in Apple Home as a switch. Turn the switch off and the display sleeps; turn it on and the display wakes. When the display sleeps or wakes on its own, the switch follows, so HomeKit automations can react to it. [Details about my setup can be found on my site](http://www.tmproductions.com/projects-blog/2021/1/24/auto-office-through-homekit).

Written in Swift with SwiftUI. It requires macOS 26, and since it's just for me I haven't added compatibility for older versions.

## Version 2: a native HomeKit accessory

Earlier versions didn't talk to HomeKit themselves. They reported display sleep and wake to a [Homebridge](https://homebridge.io) server through [homebridge-http-webhooks](https://www.npmjs.com/package/homebridge-http-webhooks), and ran an HTTP server so Homebridge could ask them to sleep or wake the display.

The daemon is now a proper HomeKit accessory. It speaks the HomeKit Accessory Protocol (HAP) directly, advertises itself on the local network with Bonjour, and pairs with the Home app like any other HomeKit device. Homebridge, the webhooks plugin and the HTTP server are no longer needed. The last version that worked with Homebridge is tagged `v1-homebridge`.

## Pairing

1. Launch the app and open its menu bar window.
2. Under **HomeKit**, note the setup code, or click it to show a QR code.
3. In the Home app, choose **Add Accessory** and scan the QR code or enter the code.

The setup code, device ID and pairings are kept across launches, so the Mac stays paired after a restart. Each Mac gets its own setup ID, so several Macs running the daemon can share a network. I have it running on three.

If pairing gets confused, **Reset Pairing** clears the stored pairings so the Home app can pair again with the same code. **Full Reset** also generates a new device ID, identity and setup code; remove the accessory from the Home app before pairing again.

## Features

Everything is configured from the menu bar window:

- **Enabled** turns the HomeKit accessory on or off.
- **Wait X seconds before reporting display sleep** gives you time to wake the display again before HomeKit hears about it. Useful when the display slept while you were looking at another machine and you don't want your automations to run yet.
- **Respond to Sleep Requests** and **Respond to Wake Requests** let you ignore one direction. I use this on a less-used Mac so it always sleeps with the others but only wakes when I wake it myself.
- **Act only when plugged in** ignores requests while a laptop is on battery.
- **Load Agent** installs a LaunchAgent so the daemon starts at login and is restarted if it quits.
- **Sleep Display Now** sleeps the display immediately.
- **Recent Log** shows recent events and errors, and can be copied.

## HomeKit library

HAP support comes from [hap-swift](https://github.com/acumen-dev/hap-swift) (Apache 2.0), included in this repository as a local Swift package in `hap-swift/`, with fixes I needed for pairing with the Home app.
