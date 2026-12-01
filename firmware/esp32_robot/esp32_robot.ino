/*
 * EggBuddy robot firmware — ESP32 DevKit V1 (ESP32-WROOM-32)
 *
 * BLE peripheral that drives one 360° (continuous rotation) servo and reports
 * TTP223 touch events. Protocol matches lib/features/robot/ble_protocol.dart.
 *
 * Board package : "esp32" by Espressif (Arduino core 2.x or 3.x)
 * Board         : "ESP32 Dev Module"
 * Libraries     : ESP32Servo (Library Manager, by Kevin Harrington / madhephaestus)
 *                 BLE is built into the ESP32 core.
 *
 * ---------------------------------------------------------------- Wiring --
 *   360° servo signal (orange/yellow) -> GPIO 13
 *   360° servo +V (red)               -> 5 V from a separate supply / battery
 *   360° servo GND (brown/black)      -> GND (shared with ESP32 GND!)
 *   TTP223 VCC                        -> 3V3
 *   TTP223 GND                        -> GND
 *   TTP223 I/O                        -> GPIO 4
 *   Status LED                        -> GPIO 2 (on-board blue LED)
 *   (Optional 2nd servo for differential drive -> GPIO 14, see USE_TWO_SERVOS)
 *
 *   Do NOT power the servo from the ESP32 3V3 pin: stall current resets the
 *   board. Never use GPIO 12 (flash-voltage strapping pin) for anything.
 *
 * ---------------------------------------------------------------- Protocol --
 *   Service  6e400001-b5a3-f393-e0a9-e50e24dcca9e
 *   Command  6e400002-...  (write / write without response)  phone -> robot
 *   Event    6e400003-...  (notify)                          robot -> phone
 *
 *   Commands : F:<0-100> B:<0-100> L:<0-100> R:<0-100> S W P
 *   Events   : HELLO:EggBuddy:<ver>  T:1  T:0  OK:<cmd>  PONG  ERR:<reason>
 *
 *   Safety: if no movement command arrives for MOVE_TIMEOUT_MS the servo stops.
 */

#include <Arduino.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>
#include <ESP32Servo.h>

// ------------------------------------------------------------ configuration
#define DEVICE_NAME      "EggBuddy"
#define FW_VERSION       "1.0"

#define SERVICE_UUID     "6e400001-b5a3-f393-e0a9-e50e24dcca9e"
#define COMMAND_UUID     "6e400002-b5a3-f393-e0a9-e50e24dcca9e"
#define EVENT_UUID       "6e400003-b5a3-f393-e0a9-e50e24dcca9e"

#define SERVO_PIN        13
#define SERVO2_PIN       14
#define TOUCH_PIN        4
#define LED_PIN          2

// 0 = one continuous servo (F/B spin it CW/CCW, L/R spin slowly CCW/CW).
// 1 = two continuous servos as a differential drive (left = SERVO_PIN).
#define USE_TWO_SERVOS   0

// Continuous servo pulse widths (µs). Tune STOP_US until the servo is still
// at "S" — cheap servos are often off by 10–40 µs. Some servos also have a
// small trim screw for this.
#define STOP_US          1500
#define SPAN_US          500      // 1000..2000 µs at full speed
#define TURN_SCALE       0.6f     // L/R speed factor in single-servo mode
#define INVERT_SERVO     false    // flip if "forward" spins the wrong way

#define MOVE_TIMEOUT_MS  1000     // stop if the phone goes quiet
#define TOUCH_DEBOUNCE_MS 40

// ---------------------------------------------------------------- globals
Servo servoA;
#if USE_TWO_SERVOS
Servo servoB;
#endif

BLEServer*         server   = nullptr;
BLECharacteristic* eventChr = nullptr;

volatile bool deviceConnected = false;
bool wasConnected = false;
bool helloPending = false;

unsigned long lastMoveCmdMs = 0;
bool moving = false;

bool touchState = false;
bool touchRaw = false;
unsigned long touchChangedMs = 0;

// Simple single-producer queue so BLE callbacks don't touch hardware directly.
static QueueHandle_t cmdQueue;
struct CmdMsg { char text[24]; };

// ---------------------------------------------------------------- helpers
void notify(const String& msg) {
  if (!deviceConnected || eventChr == nullptr) return;
  eventChr->setValue((uint8_t*)msg.c_str(), msg.length());
  eventChr->notify();
}

int speedToUs(float signedSpeed) {          // -100..100
  if (INVERT_SERVO) signedSpeed = -signedSpeed;
  signedSpeed = constrain(signedSpeed, -100.0f, 100.0f);
  return STOP_US + (int)(signedSpeed * SPAN_US / 100.0f);
}

void setMotors(float left, float right) {   // -100..100 each
#if USE_TWO_SERVOS
  servoA.writeMicroseconds(speedToUs(left));
  servoB.writeMicroseconds(speedToUs(-right));  // mirrored mounting
#else
  (void)right;
  servoA.writeMicroseconds(speedToUs(left));
#endif
}

void stopMotors() {
  setMotors(0, 0);
  moving = false;
}

void drive(char dir, int speed) {
  float s = constrain(speed, 0, 100);
#if USE_TWO_SERVOS
  switch (dir) {
    case 'F': setMotors( s,  s); break;
    case 'B': setMotors(-s, -s); break;
    case 'L': setMotors(-s,  s); break;
    case 'R': setMotors( s, -s); break;
  }
#else
  switch (dir) {
    case 'F': setMotors( s, 0); break;
    case 'B': setMotors(-s, 0); break;
    case 'L': setMotors(-s * TURN_SCALE, 0); break;
    case 'R': setMotors( s * TURN_SCALE, 0); break;
  }
#endif
  moving = s > 0;
  lastMoveCmdMs = millis();
}

void wiggle() {
  for (int i = 0; i < 3; i++) {
    setMotors(60, -60); delay(180);
    setMotors(-60, 60); delay(180);
  }
  stopMotors();
}

void handleCommand(const String& raw) {
  String cmd = raw;
  cmd.trim();
  if (cmd.isEmpty()) return;

  char c = cmd.charAt(0);
  if ((c == 'F' || c == 'B' || c == 'L' || c == 'R') && cmd.length() >= 3 && cmd.charAt(1) == ':') {
    int speed = cmd.substring(2).toInt();
    if (speed < 0 || speed > 100) { notify("ERR:speed"); return; }
    drive(c, speed);
    // No ACK for drive commands: they repeat every 250 ms.
  } else if (cmd == "S") {
    stopMotors();
    notify("OK:S");
  } else if (cmd == "W") {
    wiggle();
    notify("OK:W");
  } else if (cmd == "P") {
    notify("PONG");
  } else {
    notify("ERR:unknown");
  }
}

// ------------------------------------------------------------ BLE callbacks
class ServerCallbacks : public BLEServerCallbacks {
  void onConnect(BLEServer*) override {
    deviceConnected = true;
    helloPending = true;
  }
  void onDisconnect(BLEServer*) override {
    deviceConnected = false;
  }
};

class CommandCallbacks : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic* chr) override {
    // getValue() is std::string on core 2.x and String on core 3.x;
    // c_str() works for both.
    CmdMsg msg{};
    strncpy(msg.text, chr->getValue().c_str(), sizeof(msg.text) - 1);
    xQueueSend(cmdQueue, &msg, 0);
  }
};

// ------------------------------------------------------------------ setup
void setup() {
  Serial.begin(115200);
  delay(200);
  Serial.println("\nEggBuddy robot " FW_VERSION " starting");

  pinMode(LED_PIN, OUTPUT);
  digitalWrite(LED_PIN, LOW);
  pinMode(TOUCH_PIN, INPUT_PULLDOWN);   // TTP223 default: HIGH while touched

  ESP32PWM::allocateTimer(0);
  servoA.setPeriodHertz(50);
  servoA.attach(SERVO_PIN, 1000, 2000);
#if USE_TWO_SERVOS
  servoB.setPeriodHertz(50);
  servoB.attach(SERVO2_PIN, 1000, 2000);
#endif
  stopMotors();

  cmdQueue = xQueueCreate(16, sizeof(CmdMsg));

  BLEDevice::init(DEVICE_NAME);
  server = BLEDevice::createServer();
  server->setCallbacks(new ServerCallbacks());   // lives for program lifetime

  BLEService* service = server->createService(SERVICE_UUID);

  BLECharacteristic* cmdChr = service->createCharacteristic(
      COMMAND_UUID,
      BLECharacteristic::PROPERTY_WRITE | BLECharacteristic::PROPERTY_WRITE_NR);
  cmdChr->setCallbacks(new CommandCallbacks());

  eventChr = service->createCharacteristic(
      EVENT_UUID, BLECharacteristic::PROPERTY_NOTIFY);
  eventChr->addDescriptor(new BLE2902());

  service->start();

  BLEAdvertising* adv = BLEDevice::getAdvertising();
  adv->addServiceUUID(SERVICE_UUID);
  adv->setScanResponse(true);
  BLEDevice::startAdvertising();
  Serial.println("Advertising as \"" DEVICE_NAME "\"");
}

// ------------------------------------------------------------------- loop
void loop() {
  const unsigned long now = millis();

  // Commands from BLE.
  CmdMsg msg;
  while (xQueueReceive(cmdQueue, &msg, 0) == pdTRUE) {
    handleCommand(String(msg.text));
  }

  // Safety stop when the phone stops sending.
  if (moving && now - lastMoveCmdMs > MOVE_TIMEOUT_MS) {
    stopMotors();
    Serial.println("Move timeout -> stop");
  }

  // Touch sensor with debounce.
  bool raw = digitalRead(TOUCH_PIN) == HIGH;
  if (raw != touchRaw) {
    touchRaw = raw;
    touchChangedMs = now;
  }
  if (touchRaw != touchState && now - touchChangedMs > TOUCH_DEBOUNCE_MS) {
    touchState = touchRaw;
    notify(touchState ? "T:1" : "T:0");
    Serial.println(touchState ? "Touch" : "Release");
  }

  // Connection changes.
  if (deviceConnected && helloPending) {
    // Give the phone time to enable notifications before saying hello.
    static unsigned long connectedAt = 0;
    if (connectedAt == 0) connectedAt = now;
    if (now - connectedAt > 1200) {
      notify("HELLO:" DEVICE_NAME ":" FW_VERSION);
      helloPending = false;
      connectedAt = 0;
    }
  }
  if (deviceConnected != wasConnected) {
    wasConnected = deviceConnected;
    digitalWrite(LED_PIN, deviceConnected ? HIGH : LOW);
    Serial.println(deviceConnected ? "Phone connected" : "Phone disconnected");
    if (!deviceConnected) {
      stopMotors();
      delay(300);
      BLEDevice::startAdvertising();   // allow reconnect
    }
  }

  // Blink while waiting for a phone.
  if (!deviceConnected) {
    digitalWrite(LED_PIN, (now / 500) % 2);
  }

  delay(5);
}
