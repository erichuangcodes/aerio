#include <SPI.h> 
#include <WiFiNINA.h>
#include <Wire.h>
#include "SparkFun_SGP40_Arduino_Library.h"

SGP40 sgp;

// WiFi credentials — UPDATE THESE for your network
char ssid[] = "YOUR_WIFI_SSID";
char pass[] = "YOUR_WIFI_PASSWORD";

// Server configuration — UPDATE with your computer's IP
char server[] = "YOUR_SERVER_IP";
int port = 8080;
String path = "/sensor";
const char* serverUrl = "http://YOUR_SERVER_IP:8080/fan_speed";
int fanPin = 3;
WiFiClient client;

int currentFanSpeed = 100;
unsigned long lastSpeedCheck = 0;
const unsigned long speedCheckInterval = 5000;
#define SPEAKER_PIN 6

void setup() {
  pinMode(SPEAKER_PIN, OUTPUT);
  analogWrite(SPEAKER_PIN, 0); 
  Serial.begin(9600);
  pinMode(fanPin, OUTPUT);
  analogWrite(fanPin, currentFanSpeed);
  while (!Serial);

  // Initialize SGP40
  Wire.begin();
  Serial.println("Program starting...");
  if (!sgp.begin(Wire)) {
    Serial.println(F("ERROR: SGP40 not detected."));
    while (1) delay(100);
  }
  Serial.println(F("SGP40 initialized. Waiting for warm-up (~60 s)..."));
  delay(6000);

  // Connect to WiFi
  connectToWiFi();
}

void loop() {
  if (WiFi.status() == WL_CONNECTED) {
    // Check for updated fan speed
    int newSpeed = getFanSpeed();
    Serial.print("Received fan speed from server: ");
    Serial.println(newSpeed);
    if (newSpeed != currentFanSpeed) {
      currentFanSpeed = newSpeed;
      analogWrite(fanPin, currentFanSpeed);
      Serial.print("Updated fan speed: ");
      Serial.println(currentFanSpeed);
    }

    // Read VOC index from sensor
    int32_t vocIndex = sgp.getVOCindex(45.0F, 22.0F);
    if (vocIndex == -100) {
      Serial.println(F("VOC index calculation failed"));
    } else {
      String jsonPayload = "{\"vocIndex\":" + String(vocIndex) + "}";

      if (sendToServer(jsonPayload)) {
        Serial.println("VOC data sent successfully");
      } else {
        Serial.println("Failed to send VOC data");
      }
    }

  } else {
    Serial.println("WiFi disconnected");
  }

  delay(2000);
}

// Speaker functions
void beep(int frequency, int duration) {
  tone(SPEAKER_PIN, frequency, duration);
  delay(duration);
  noTone(SPEAKER_PIN);
}

void playTone(int frequency, int volume) {
  analogWrite(SPEAKER_PIN, volume);
  tone(SPEAKER_PIN, frequency);
}

void stopSound() {
  noTone(SPEAKER_PIN);
  analogWrite(SPEAKER_PIN, 0);
}

void alertSound() {
  playTone(1000, 200);
  delay(500);
  playTone(1500, 255);
  delay(500);
  stopSound();
}

int getFanSpeed() {
  if (client.connect(server, port)) {
    client.println("GET /fan_speed HTTP/1.1");
    client.println("Host: " + String(server));
    client.println("Connection: close");
    client.println();
    
    unsigned long timeout = millis();
    while (!client.available() && millis() - timeout < 2000) {
      delay(10);
    }
    
    if (client.available()) {
      while (client.available() && client.read() != '{') {}
      
      String json = client.readStringUntil('}');
      json = "{" + json + "}";
      
      int start = json.indexOf("\"speed\":");
      if (start != -1) {
        int end = json.indexOf(",", start);
        if (end == -1) end = json.indexOf("}", start);
        String speedStr = json.substring(start + 8, end);
        Serial.println(json);
        return speedStr.toInt();
      }
    }
    client.stop();
  }
  Serial.println("No speed update");
  return currentFanSpeed;
}

bool sendToServer(String payload) {
  Serial.print("Connecting to ");
  Serial.print(server);
  Serial.print(":");
  Serial.print(port);
  Serial.println("...");
  
  if (client.connect(server, port)) {
    Serial.println("TCP connection established!");
    
    client.println("POST " + path + " HTTP/1.1");
    client.println("Host: " + String(server));
    client.println("Content-Type: application/json");
    client.print("Content-Length: ");
    client.println(payload.length());
    client.println("Connection: close");
    client.println();
    client.println(payload);
    
    Serial.println("Request sent!");
    return true;
  }
  
  Serial.println("Connection failed");
  return false;
}

void connectToWiFi() {
  Serial.print("Connecting to WiFi: ");
  Serial.println(ssid);
  
  while (WiFi.begin(ssid, pass) != WL_CONNECTED) {
    Serial.print(".");
    delay(1000);
  }

  Serial.println("\nConnected to WiFi!");
  Serial.print("IP Address: ");
  Serial.println(WiFi.localIP());
}
