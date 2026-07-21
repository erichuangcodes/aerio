# Aerio — Smart Air Quality Mask

Aerio is an IoT-powered smart mask system that monitors air quality in real time and provides fan speed control through a mobile dashboard.

## Architecture

The system has three components that communicate over a local WiFi network:

```
[SGP40 Sensor + Arduino] --(HTTP POST)--> [Flask Server] <--(HTTP)--> [Flutter App]
```

1. **Arduino (Sensor + Fan)** — Reads VOC levels from an SGP40 sensor, sends data to the server, and adjusts fan speed based on commands from the app.
2. **Flask Server (Bridge)** — Receives sensor data from the Arduino and fan speed commands from the Flutter app. Stores both as JSON files.
3. **Flutter App (Dashboard)** — Displays real-time AQI, pollutant levels, filter status, breath rate, and a fan speed slider.

## Project Structure

```
aerio/
├── arduino/
│   └── aerio_sensor/
│       └── aerio_sensor.ino      # Arduino sketch (WiFiNINA + SGP40)
├── server/
│   ├── app.py                    # Flask server
│   └── requirements.txt
├── flutter_app/
│   └── lib/
│       └── main.dart             # Flutter dashboard
├── data/                         # Created at runtime (gitignored)
├── .gitignore
└── README.md
```

## Setup

### 1. Flask Server

```bash
cd server
pip install -r requirements.txt
python app.py
```

The server starts on `0.0.0.0:8080`. Note your computer's local IP address (e.g. `192.168.1.100`).

### 2. Arduino

**Hardware required:**
- Arduino board with WiFiNINA (e.g. Arduino MKR WiFi 1010, Nano 33 IoT)
- SparkFun SGP40 VOC sensor (I2C)
- DC fan on PWM pin 3
- Speaker on PWM pin 6 (optional)

**Software setup:**
1. Install the Arduino IDE
2. Install libraries via Library Manager:
   - `WiFiNINA`
   - `SparkFun SGP40 Arduino Library`
3. Open `arduino/aerio_sensor/aerio_sensor.ino`
4. Update the configuration at the top of the file:
   ```cpp
   char ssid[] = "YOUR_WIFI_SSID";
   char pass[] = "YOUR_WIFI_PASSWORD";
   char server[] = "YOUR_SERVER_IP";  // the IP from step 1
   ```
5. Upload to your board

### 3. Flutter App

```bash
cd flutter_app
```

1. Update the server IP in `lib/main.dart`:
   ```dart
   const String kServerIP = 'YOUR_SERVER_IP';
   ```
2. Make sure your `pubspec.yaml` includes:
   ```yaml
   dependencies:
     flutter:
       sdk: flutter
     http: ^1.1.0
     path_provider: ^2.1.0
   ```
3. Run the app:
   ```bash
   flutter run
   ```

## How It Works

- The **SGP40 sensor** measures Volatile Organic Compounds (VOCs) and produces a VOC index (0–500).
- The **Arduino** sends this index to the Flask server every 2 seconds via HTTP POST.
- The **Flutter app** reads the latest VOC data from the server and displays it on an AQI gauge.
- The **fan speed slider** in the app sends a speed value (0–255) to the server, which the Arduino polls and applies to the fan via PWM.

## Network Requirements

All three components must be on the **same local network**. The server IP must be consistent — use a static IP or check it before each session.

## License

MIT
