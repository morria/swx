# SWX

Space weather and HF propagation for amateur radio operators, for iPhone and iPad (iOS 26).

- **Bands**: a great-circle map for each band from 160 m to 10 m, centred on your grid square, with a time slider and animation for the next 24 hours. Two prediction layers:
  - **Live Model**: a simple model driven by NOAA's real-time ionosphere (GloTEC), flare absorption (D-RAP) and aurora forecast.
  - **VOACAP**: circuit reliability for your mode and power, computed on the device with [Voacap](https://github.com/morria/voacap), a Swift translation of the VOACAP engine.
- **SWX**: solar flux, sunspot number, X-ray flux, K and A indices, Dst, solar wind and protons, with NOAA's R/S/G scales.
- **Sun**: current solar images from NOAA SWPC, with zoom.
- **Forecast**: NOAA's three-day and 27-day outlooks.
- **Alerts**: optional notifications for geomagnetic storms, radio blackouts, radiation storms and excellent conditions.

All data comes from the NOAA Space Weather Prediction Center. Your location stays on the device.

## Building

The Xcode project is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `project.yml`:

```bash
xcodegen generate
```

Open `SpaceWeather.xcodeproj` and set your own development team. Use the Release configuration on a device: the VOACAP package is slow when built without optimisation.
