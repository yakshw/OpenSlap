# ✋ OpenSlap

![OpenSlap Screenshot](screenshot.png?v=1)

**OpenSlap** is a free, modern, open-source, and highly customizable macOS utility that playfully turns your MacBook into an interactive soundboard. It uses your Apple Silicon MacBook's built-in accelerometer (via low-level `IOKit` HID streams) to detect physical taps or "slaps" on your laptop's casing and trigger sound effects!

Consider it a 100% free, flexible, and powerful open-source alternative to apps like Slapmac.

## ✨ Features
- **Accelerometer Detection**: Native, lightweight background parsing of the `AppleSPUHIDDevice` memory streams.
- **Custom Sensitivity & Cooldown**: Adjust the minimum force required to trigger a sound and tweak debounce limits through slick UI sliders.
- **Custom Sound Management**: Easily drag-and-drop your own `.mp3` or `.wav` files into a dedicated `Application Support` folder linked natively in the UI!
- **MagSafe Charging Feedback**: OpenSlap intercepts `IOPowerSources` IOKit events to play specific (or custom) sounds when you connect or disconnect your MagSafe adapter!
- **Randomized Modes**: Toggle the built-in "Sexy Mode" or "Random Custom Sound" to generate an unpredictable, fun experience on every hit.
- **Perfect Native UI**: A gorgeous custom SwiftUI popover designed for the macOS Menu Bar.

## ⚙️ Requirements
- Any **Apple Silicon** Mac (M1, M2, M3 series processors).
- macOS 13 Ventura or newer (macOS 14 Sonoma recommended).

## 🚀 Installation & Building
1. Clone this repository to your local machine.
2. Open Terminal and navigate into the `OpenSlap` directory.
3. Run the automated build script:
```bash
./build_app.sh
```
4. The script will generate an `OpenSlap.app` bundle in the same directory.
5. Double click `OpenSlap.app` to launch it! It will reside quietly and securely in your Menu Bar.

## 📁 Managing Your Custom Sounds
Click on the **Open Custom Sounds Folder** link right from the app settings menu. Simply drop your MP3 files into the Finder window that opens, and click the refresh button in the app. Your files will instantly appear in the picker!

## 📝 License
MIT License. Feel free to fork, customize, and hit your laptop as hard as you want! 
*(Disclaimer: Neither the original creator nor contributors are responsible for any broken MacBook components or screens. Slap responsibly!)*

## 🙏 Acknowledgements

OpenSlap was built on the shoulders of giants. Big thanks to these open-source projects that made the low-level sensor reverse-engineering possible:

| Project | What we learned from it |
|---------|--------------------------|
| [olvvier/apple-silicon-accelerometer](https://github.com/olvvier/apple-silicon-accelerometer) | Full breakdown of how `AppleSPUHIDDevice` works, IOKit HID callback registration, and raw byte offsets for X/Y/Z accelerometer data |
| [taigrr/spank](https://github.com/taigrr/spank) | Proof-of-concept slap detection using Apple Silicon accelerometer via IOKit HID |
| [pirate/mac-hardware-toys](https://github.com/pirate/mac-hardware-toys) | Broad reference for reading accelerometer, fan speed, and other sensor data programmatically on macOS |
| [SlapMac](https://slapmac.com/) | Original inspiration for the concept |

Also a great read: [Your MacBook has an accelerometer and you can read it in real time](https://medium.com/@oli.bourbonnais/your-macbook-has-an-accelerometer-and-you-can-read-it-in-real-time-in-python-28d9395fb180) by Olivier Bourbonnais.
