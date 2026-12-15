/*
 * EggBuddy camera firmware — ESP32-CAM (AI-Thinker, OV2640, 4 MB PSRAM)
 *
 * Streams MJPEG over Wi-Fi for the app's live view and vision features.
 *   http://<ip>:81/stream   MJPEG stream (use this in the app)
 *   http://<ip>/            status page
 *   http://<ip>/capture     single JPEG
 *
 * Wi-Fi: tries your router first (WIFI_SSID / WIFI_PASS). If that fails within
 * 15 s it starts its own hotspot "EggBuddy-Cam" (password eggbuddy123) and the
 * stream is at http://192.168.4.1:81/stream. Note: while the phone is on that
 * hotspot it usually has no internet, so Gemini activities fall back to the
 * offline question bank.
 *
 * Board package : "esp32" by Espressif (2.x or 3.x)
 * Board         : "AI Thinker ESP32-CAM"
 * Settings      : PSRAM Enabled, Partition "Huge APP (3MB No OTA)"
 * Flashing      : ESP32-CAM-MB USB board, or FTDI 5 V with GPIO0 -> GND during
 *                 reset. Remove the GPIO0 jumper and press RESET to run.
 * Power         : stable 5 V, at least 500 mA (brown-outs cause reboots).
 */

#include <Arduino.h>
#include <WiFi.h>
#include "esp_camera.h"
#include "esp_http_server.h"
#include "soc/soc.h"
#include "soc/rtc_cntl_reg.h"

// ------------------------------------------------------------ configuration
const char* WIFI_SSID = "YOUR_WIFI_NAME";      // <-- change me
const char* WIFI_PASS = "YOUR_WIFI_PASSWORD";  // <-- change me

const char* AP_SSID = "EggBuddy-Cam";
const char* AP_PASS = "eggbuddy123";           // min 8 chars

// 400x296 (CIF): smoother and steadier over Wi-Fi than 640x480 (about
// half the data per frame). QVGA = fastest, VGA = sharpest but slower.
#define FRAME_SIZE   FRAMESIZE_CIF
#define JPEG_QUALITY 12              // 10 (best) .. 63 (worst)
#define FLASH_LED_PIN 4              // bright white LED, keep off

// ---------------------------------------------- AI-Thinker camera pin map
#define PWDN_GPIO_NUM     32
#define RESET_GPIO_NUM    -1
#define XCLK_GPIO_NUM      0
#define SIOD_GPIO_NUM     26
#define SIOC_GPIO_NUM     27
#define Y9_GPIO_NUM       35
#define Y8_GPIO_NUM       34
#define Y7_GPIO_NUM       39
#define Y6_GPIO_NUM       36
#define Y5_GPIO_NUM       21
#define Y4_GPIO_NUM       19
#define Y3_GPIO_NUM       18
#define Y2_GPIO_NUM        5
#define VSYNC_GPIO_NUM    25
#define HREF_GPIO_NUM     23
#define PCLK_GPIO_NUM     22

#define PART_BOUNDARY "eggbuddyframe"
static const char* STREAM_CONTENT_TYPE =
    "multipart/x-mixed-replace;boundary=" PART_BOUNDARY;
static const char* STREAM_BOUNDARY = "\r\n--" PART_BOUNDARY "\r\n";
static const char* STREAM_PART =
    "Content-Type: image/jpeg\r\nContent-Length: %u\r\n\r\n";

httpd_handle_t webServer = nullptr;
httpd_handle_t streamServer = nullptr;
String ipText;

// ------------------------------------------------------------------ camera
bool initCamera() {
  camera_config_t c = {};
  c.ledc_channel = LEDC_CHANNEL_0;
  c.ledc_timer = LEDC_TIMER_0;
  c.pin_d0 = Y2_GPIO_NUM;
  c.pin_d1 = Y3_GPIO_NUM;
  c.pin_d2 = Y4_GPIO_NUM;
  c.pin_d3 = Y5_GPIO_NUM;
  c.pin_d4 = Y6_GPIO_NUM;
  c.pin_d5 = Y7_GPIO_NUM;
  c.pin_d6 = Y8_GPIO_NUM;
  c.pin_d7 = Y9_GPIO_NUM;
  c.pin_xclk = XCLK_GPIO_NUM;
  c.pin_pclk = PCLK_GPIO_NUM;
  c.pin_vsync = VSYNC_GPIO_NUM;
  c.pin_href = HREF_GPIO_NUM;
  c.pin_sccb_sda = SIOD_GPIO_NUM;
  c.pin_sccb_scl = SIOC_GPIO_NUM;
  c.pin_pwdn = PWDN_GPIO_NUM;
  c.pin_reset = RESET_GPIO_NUM;
  c.xclk_freq_hz = 20000000;
  c.pixel_format = PIXFORMAT_JPEG;
  c.grab_mode = CAMERA_GRAB_LATEST;   // always send the newest frame

  if (psramFound()) {
    c.frame_size = FRAME_SIZE;
    c.jpeg_quality = JPEG_QUALITY;
    c.fb_count = 2;
    c.fb_location = CAMERA_FB_IN_PSRAM;
  } else {
    Serial.println("No PSRAM: falling back to QVGA");
    c.frame_size = FRAMESIZE_QVGA;
    c.jpeg_quality = 15;
    c.fb_count = 1;
    c.fb_location = CAMERA_FB_IN_DRAM;
  }

  esp_err_t err = esp_camera_init(&c);
  if (err != ESP_OK) {
    Serial.printf("Camera init failed: 0x%x\n", err);
    return false;
  }
  sensor_t* s = esp_camera_sensor_get();
  // Uncomment if the image is upside down / mirrored for your mounting:
  // s->set_vflip(s, 1);
  // s->set_hmirror(s, 1);
  s->set_brightness(s, 1);
  return true;
}

// ---------------------------------------------------------------- handlers
static esp_err_t streamHandler(httpd_req_t* req) {
  esp_err_t res = httpd_resp_set_type(req, STREAM_CONTENT_TYPE);
  if (res != ESP_OK) return res;
  httpd_resp_set_hdr(req, "Access-Control-Allow-Origin", "*");
  httpd_resp_set_hdr(req, "Cache-Control", "no-cache");

  char partBuf[64];
  while (true) {
    camera_fb_t* fb = esp_camera_fb_get();
    if (!fb) {
      Serial.println("Frame capture failed");
      res = ESP_FAIL;
      break;
    }
    res = httpd_resp_send_chunk(req, STREAM_BOUNDARY, strlen(STREAM_BOUNDARY));
    if (res == ESP_OK) {
      size_t hlen = snprintf(partBuf, sizeof(partBuf), STREAM_PART, fb->len);
      res = httpd_resp_send_chunk(req, partBuf, hlen);
    }
    if (res == ESP_OK) {
      res = httpd_resp_send_chunk(req, (const char*)fb->buf, fb->len);
    }
    esp_camera_fb_return(fb);
    if (res != ESP_OK) break;   // client went away
  }
  return res;
}

static esp_err_t captureHandler(httpd_req_t* req) {
  camera_fb_t* fb = esp_camera_fb_get();
  if (!fb) {
    httpd_resp_send_500(req);
    return ESP_FAIL;
  }
  httpd_resp_set_type(req, "image/jpeg");
  httpd_resp_set_hdr(req, "Access-Control-Allow-Origin", "*");
  esp_err_t res = httpd_resp_send(req, (const char*)fb->buf, fb->len);
  esp_camera_fb_return(fb);
  return res;
}

static esp_err_t indexHandler(httpd_req_t* req) {
  // No live <img> here on purpose: the stream serves ONE client at a time,
  // so an open browser tab would block the app. Show a still + a link.
  String html =
      "<!doctype html><html><head><meta name=viewport content='width=device-width'>"
      "<title>EggBuddy Cam</title></head><body style='font-family:sans-serif'>"
      "<h1>EggBuddy Cam</h1><p>Stream URL for the app:</p><pre>http://" +
      ipText + ":81/stream</pre>"
      "<p><img src='/capture' style='width:100%;max-width:640px'></p>"
      "<p>Camera works if you see a picture above. "
      "<b>Close this tab before opening the camera in the app</b> "
      "(the live stream allows one viewer at a time).</p></body></html>";
  httpd_resp_set_type(req, "text/html");
  return httpd_resp_send(req, html.c_str(), html.length());
}

void startServers() {
  httpd_config_t cfg = HTTPD_DEFAULT_CONFIG();
  cfg.server_port = 80;
  cfg.ctrl_port = 32768;
  httpd_uri_t indexUri = {"/", HTTP_GET, indexHandler, nullptr};
  httpd_uri_t captureUri = {"/capture", HTTP_GET, captureHandler, nullptr};
  if (httpd_start(&webServer, &cfg) == ESP_OK) {
    httpd_register_uri_handler(webServer, &indexUri);
    httpd_register_uri_handler(webServer, &captureUri);
  }

  // Separate server so a running stream doesn't block the status page.
  cfg.server_port = 81;
  cfg.ctrl_port = 32769;
  httpd_uri_t streamUri = {"/stream", HTTP_GET, streamHandler, nullptr};
  if (httpd_start(&streamServer, &cfg) == ESP_OK) {
    httpd_register_uri_handler(streamServer, &streamUri);
  }
}

// ------------------------------------------------------------------- Wi-Fi
void startWifi() {
  WiFi.mode(WIFI_STA);
  WiFi.setSleep(false);   // lower latency streaming
  WiFi.begin(WIFI_SSID, WIFI_PASS);
  Serial.printf("Connecting to %s", WIFI_SSID);
  unsigned long start = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - start < 15000) {
    delay(500);
    Serial.print('.');
  }
  Serial.println();

  if (WiFi.status() == WL_CONNECTED) {
    ipText = WiFi.localIP().toString();
    Serial.println("Wi-Fi connected");
  } else {
    Serial.println("Router not found -> starting hotspot");
    WiFi.disconnect(true);
    WiFi.mode(WIFI_AP);
    WiFi.softAP(AP_SSID, AP_PASS);
    ipText = WiFi.softAPIP().toString();
    Serial.printf("Hotspot \"%s\" password \"%s\"\n", AP_SSID, AP_PASS);
  }
  Serial.println("==============================================");
  Serial.printf("  Stream URL for the app: http://%s:81/stream\n", ipText.c_str());
  Serial.println("==============================================");
}

void setup() {
  WRITE_PERI_REG(RTC_CNTL_BROWN_OUT_REG, 0);   // avoid reset loops on weak USB power
  Serial.begin(115200);
  Serial.println("\nEggBuddy Cam starting");

  pinMode(FLASH_LED_PIN, OUTPUT);
  digitalWrite(FLASH_LED_PIN, LOW);

  if (!initCamera()) {
    Serial.println("Restarting in 5 s…");
    delay(5000);
    ESP.restart();
  }
  startWifi();
  startServers();
}

void loop() {
  // Reconnect to the router if the link drops (station mode only).
  static unsigned long lastCheck = 0;
  if (WiFi.getMode() == WIFI_STA && millis() - lastCheck > 10000) {
    lastCheck = millis();
    if (WiFi.status() != WL_CONNECTED) {
      Serial.println("Wi-Fi lost, reconnecting");
      WiFi.reconnect();
    }
  }
  delay(100);
}
