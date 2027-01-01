# Kosmurge

*Shape your worlds.*

**Created by [MadeinTaly](https://github.com/MadeinTaly)** · Copyright © 2026 MadeinTaly · [AGPL-3.0](LICENSE)

Your aquariums and terrariums on the phone, each with its devices: lamps with [Heliarch](https://github.com/MadeinTaly/Heliarch), those behind one or more
[Heliarch Commander](https://github.com/MadeinTaly/Heliarch-commander), the doser and the pH and temperature probes of [Coralchemy](https://github.com/MadeinTaly/Coralchemy),
the camera of [Shoalgaze](https://github.com/MadeinTaly/Shoalgaze). Android and iOS from the same source.

**[Download the APK](https://github.com/MadeinTaly/Kosmurge/releases/latest)** for Android. For iOS there is only the source.

It is a client: the state of each device, and inside, the page that the device serves, as a browser would show it. There is no copy of
their interface here, so what changes there is in the app at once. The app itself only reads.

- **Worlds**: the first page shows your aquariums and terrariums. Touch one to see its devices with their values, touch a device to open its page.
  A device belongs to one world, to several or to all. The lamps of a Commander are assigned one by one. Worlds are kept on the phone.
- **Your tank on the card**: the one built in Heliarch for the lamp, or the habitat of its profile, in 3D and dark when the lamps are off. The picture is taken once, on the phone,
  with the 3D scene of the Heliarch site: that needs the internet. Without a Heliarch lamp there is a drawing.
- **At a glance**: pH, temperature and the doses of the day. At the top only what cannot wait: a value out of its thresholds, a fault, an empty bottle,
  dosing stopped because the time is unknown, a device that does not answer twice in a row. There are no notifications: the devices send their own.
- **Search at home** finds the devices on the Wi-Fi of the phone. An address can also be written, with a port or `https://` if needed.
- **Several Commanders** at once.
- **From outside**, an `https://` address with a login in front works: the login opens in the app.
- A lamp that is neither Heliarch nor behind a Commander cannot be added: add it in Commander.
- A file is not saved from inside the app: to export the YAML of a lamp, choose **Open in the browser** from the menu of its page.

## Build

Flutter 3.50 or later.

```
flutter test
flutter build apk --release
flutter build ipa            # on a Mac, with an Apple developer account
```

The Android release key is read from `ANDROID_KEYSTORE` (a file), `ANDROID_KEYSTORE_PASS` and `ANDROID_KEY_ALIAS`; without them the debug key is used.
`flutter test integration_test` runs the app on a device, with one device of each kind simulated on the device itself.
