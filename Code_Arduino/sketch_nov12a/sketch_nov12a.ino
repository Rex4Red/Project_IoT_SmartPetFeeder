#include <WiFi.h>
#include <Firebase_ESP_Client.h>
#include <HX711.h>
#include <LiquidCrystal_I2C.h>
#include <ESP32Servo.h>

// --- 1. KONFIGURASI (ISI SESUAI MILIKMU) ---
#define WIFI_SSID "Pinn"
#define WIFI_PASSWORD "kevin12343"
#define API_KEY "AIzaSyBT0xOHGPhIkZPKIgYUUbpHtahjx6XF4ec"
#define DATABASE_URL "smartpetfeeder-35ec1-default-rtdb.firebaseio.com"

// --- PERBAIKAN 1: FAKTOR KALIBRASI BARU ---
// Hasil hitungan: (262 / 17.5) * 23 = ~345
float calibration_factor = 350; 

// --- 2. PIN ---
#define LOADCELL_DOUT_PIN 19
#define LOADCELL_SCK_PIN  18
#define TRIG_PIN          5
#define ECHO_PIN          4
#define SERVO_PIN         2

FirebaseData fbDO;
FirebaseAuth auth;
FirebaseConfig config;
HX711 scale;
Servo myservo;
LiquidCrystal_I2C lcd(0x27, 16, 2);

bool signupOK = false;
unsigned long sendDataPrevMillis = 0;

bool sedangMemberiMakan = false;
int targetPakan = 20; 
int autoMode = 0; 
int autoThreshold = 50; 

// ANTI-SPAM AUTO FEED
unsigned long lastAutoFeedMillis = 0;       
const long AUTO_FEED_COOLDOWN = 5000; 

// --- FITUR BARU: TIMER LCD ALERT ---
unsigned long lastLcdAlertMillis = 0;
const long LCD_ALERT_INTERVAL = 15000; // 15 Detik

void setup() {
  Serial.begin(115200);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  while (WiFi.status() != WL_CONNECTED) { delay(300); }
  
  config.api_key = API_KEY;
  config.database_url = DATABASE_URL;
  if (Firebase.signUp(&config, &auth, "", "")) signupOK = true;

  myservo.attach(SERVO_PIN); myservo.write(0); // Pastikan posisi awal nutup
  lcd.init(); lcd.backlight();
  pinMode(TRIG_PIN, OUTPUT); pinMode(ECHO_PIN, INPUT);
  
  scale.begin(LOADCELL_DOUT_PIN, LOADCELL_SCK_PIN);
  scale.set_scale(calibration_factor);
  scale.tare(); // Reset beban jadi 0 saat nyala
}

// --- FUNGSI ANIMASI TEKS BERJALAN ---
void showStockAlert() {
  lcd.clear();
  lcd.setCursor(2, 0); 
  lcd.print("!! WARNING !!");
  
  String text = "Stok Habis ! Isi Ulang.. ";
  for (int i = 15; i >= -10; i--) {
    lcd.setCursor(0, 1);
    lcd.print("                "); 
    if (i >= 0) {
      lcd.setCursor(i, 1);
      lcd.print(text);
    } else {
      lcd.setCursor(0, 1);
      lcd.print(text.substring(-i)); 
    }
    delay(150); 
  }
  lcd.clear(); 
}

void loop() {
  if (Firebase.ready() && signupOK) {
    
    // --- UPDATE DATA & LOGIKA (Tiap 1 Detik) ---
    if (millis() - sendDataPrevMillis > 1000 || sendDataPrevMillis == 0) {
      sendDataPrevMillis = millis();

      // --- PERBAIKAN 2: STABILITAS PEMBACAAN ---
      // Menggunakan get_units(10) untuk rata-rata dari 10 data (biar halus)
      float berat = scale.get_units(1);
      
      // Deadzone: Jika berat sangat kecil (noise), anggap 0
      if (berat < 1.0) berat = 0; 

      digitalWrite(TRIG_PIN, LOW); delayMicroseconds(2);
      digitalWrite(TRIG_PIN, HIGH); delayMicroseconds(10);
      digitalWrite(TRIG_PIN, LOW);
      long duration = pulseIn(ECHO_PIN, HIGH);
      int jarak = duration * 0.034 / 2;

      // Kirim ke Firebase
      Firebase.RTDB.setFloat(&fbDO, "/petfeeder/status/berat", berat);
      Firebase.RTDB.setInt(&fbDO, "/petfeeder/status/stok_jarak", jarak);
      
      // --- LOGIKA LCD PINTAR ---
      if (!sedangMemberiMakan) {
        if (jarak > 150) { // Jika Stok Habis
          if (millis() - lastLcdAlertMillis > LCD_ALERT_INTERVAL) {
            Serial.println("LCD: Menampilkan Alert Stok Habis...");
            showStockAlert(); 
            lastLcdAlertMillis = millis(); 
          } else {
            tampilNormal(berat);
          }
        } else { // Jika Stok Aman
          tampilNormal(berat);
          lastLcdAlertMillis = millis() - LCD_ALERT_INTERVAL; 
        }
      }

      // --- BACA SETTINGAN DARI HP ---
      if (Firebase.RTDB.getInt(&fbDO, "/petfeeder/control/auto_mode")) {
        if (fbDO.dataType() == "int") autoMode = fbDO.intData();
      }
      if (Firebase.RTDB.getInt(&fbDO, "/petfeeder/control/auto_threshold")) {
        if (fbDO.dataType() == "int") autoThreshold = fbDO.intData();
      }
      if (Firebase.RTDB.getInt(&fbDO, "/petfeeder/control/target")) {
        if (fbDO.dataType() == "int") {
           int val = fbDO.intData();
           if (val > 10) targetPakan = val;
        }
      }

      // --- LOGIKA AUTO FEEDER ---
      if (autoMode == 1 && berat < autoThreshold && !sedangMemberiMakan) {
        if (millis() - lastAutoFeedMillis > AUTO_FEED_COOLDOWN) {
          int tempTarget = targetPakan; 
          targetPakan = autoThreshold; 
          BeriMakan();
          targetPakan = tempTarget; 
          lastAutoFeedMillis = millis(); 
        }
      }
    }

    // --- CEK TOMBOL MANUAL ---
    if (Firebase.RTDB.getInt(&fbDO, "/petfeeder/control/feed")) {
      if (fbDO.dataType() == "int" && fbDO.intData() == 1) {
        if (!sedangMemberiMakan) {
          BeriMakan();
          Firebase.RTDB.setInt(&fbDO, "/petfeeder/control/feed", 0);
        }
      }
    }
  }
}

void tampilNormal(float berat) {
  lcd.setCursor(0,0); lcd.print("Berat: "); lcd.print(berat,1); lcd.print("g   ");
  lcd.setCursor(0,1); 
  if(autoMode == 1) {
     if (millis() - lastAutoFeedMillis < AUTO_FEED_COOLDOWN) lcd.print("AUTO (JEDA) ");
     else lcd.print("AUTO (READY)");
  } else {
     lcd.print("MODE: MANUAL");
  }
}

void BeriMakan() {
  sedangMemberiMakan = true;
  lcd.clear(); lcd.setCursor(0,0); lcd.print("FEEDING...");
  myservo.write(0); // Buka (Sesuaikan arah, bisa 0 atau 90)
  
  unsigned long startTime = millis();
  
  // Loop Servo
  // Menggunakan get_units(1) di sini agar responsif (cepat berhenti)
  while (scale.get_units(1) < targetPakan) {
    
    // --- PERBAIKAN 3: TIMEOUT ---
    // Saya naikkan timeout jadi 3000 (3 detik) karena 500ms terlalu cepat
    // Servo belum sempat buka full nanti keburu berhenti
    if (millis() - startTime > 3000) break; 
    
    delay(45); 
  }
  
  myservo.write(15); // Tutup (Sesuaikan arah)
  lcd.clear(); lcd.print("SELESAI!");
  delay(1000);
  sedangMemberiMakan = false;
}