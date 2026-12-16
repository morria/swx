# SWX

Space weather and HF propagation for amateur radio operators, for iPhone and iPad (iOS 26).

- **Bands**: a great-circle map for each band from 160 m to 10 m, centred on your grid square, with a time slider and animation for the next 24 hours. Two prediction layers:
  - **Live Model**: a simple model driven by NOAA's real-time ionosphere (GloTEC), flare absorption (D-RAP) and aurora forecast.
  - **VOACAP**: circuit reliability for your mode and power, computed on the device with [Voacap](https://github.com/morria/voacap), a Swift translation of the VOACAP engine.
- **SWX**: solar flux, sunspot number, X-ray flux, K and A indices, Dst, solar wind and protons, with NOAA's R/S/G scales.
- **Sun**: current solar images from NOAA SWPC, with zoom.
- **Forecast**: NOAA's three-day and 27-day outlooks.
- **Meteors**: the annual meteor showers from the International Meteor Organization's calendar, with each peak predicted from the sun's position, an estimate of the current ZHR, the moon at the peak, and when each radiant is above the horizon from your grid square, for meteor scatter and for watching. Daytime showers that only radio can detect are included.
- **Alerts**: optional notifications for geomagnetic storms, radio blackouts, radiation storms and excellent conditions.

Space weather data comes from the NOAA Space Weather Prediction Center; meteor predictions are computed on the device. Your location stays on the device.

## Building

The Xcode project is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `project.yml`:

```bash
xcodegen generate
```

Open `SpaceWeather.xcodeproj` and set your own development team. Use the Release configuration on a device: the VOACAP package is slow when built without optimisation.
