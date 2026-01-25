Actúa como arquitecto senior de firmware para ESP32 usando ESP-IDF y FreeRTOS.
Quiero iniciar un proyecto C++ con una base limpia y extensible para control de GPIO usando templates.

CONTEXTO
- Framework: ESP-IDF (FreeRTOS incluido).
- Lenguaje: C++ (preferible C++20, pero no uses features innecesarias si C++17 basta).
- Objetivo: crear un “GPIO HAL” genérico (API estable) con backend ESP-IDF.
- Estilo: código de producción, claro, con decisiones justificadas en comentarios breves.

RESTRICCIONES NO NEGOCIABLES
- No exceptions, no RTTI, no new/delete, no virtual.
- Error handling con esp_err_t (sin lanzar).
- Cero macros propias (solo las de ESP-IDF si son necesarias).
- Diseñar para extender luego (PWM/Interrupt/Debounce) sin romper API.

ARQUITECTURA
- Separar “API genérica” de “acceso a hardware” con policy/backend:
  - Backend: EspIdfGpioBackend (único que incluye driver/gpio.h y llama a ESP-IDF).
  - API: clases template (DigitalOut, DigitalIn) parametrizadas por pin.

API REQUERIDA (PRIMERA ENTREGA PEQUEÑA)
1) Tipos:
- enum class PinMode { Input, Output };
- enum class Pull { None, Up, Down };
- enum class Level { Low=0, High=1 };

2) Backend:
struct EspIdfGpioBackend {
  static esp_err_t configure(gpio_num_t pin, PinMode mode, Pull pull);
  static esp_err_t write(gpio_num_t pin, Level level);
  static Level read(gpio_num_t pin);
};
- configure(): usar gpio_config_t, pin_bit_mask = (1ULL << pin), intr deshabilitado.
- write(): gpio_set_level
- read(): gpio_get_level

3) Clases template:
template<gpio_num_t Pin, class Backend=EspIdfGpioBackend, bool ActiveLow=false>
class DigitalOut {
public:
  esp_err_t begin(Pull pull=Pull::None);      // configura output
  esp_err_t set(bool on);                    // respeta ActiveLow
  esp_err_t toggle();                        // usa estado lógico interno
  bool state() const;                        // estado lógico (no lee HW)
private:
  bool logical_ = false;
};

template<gpio_num_t Pin, class Backend=EspIdfGpioBackend>
class DigitalIn {
public:
  esp_err_t begin(Pull pull=Pull::None);      // configura input
  bool is_high() const;                      // lee HW
  bool is_low() const;
};

CALIDAD Y CONTRATOS
- Agrega static_assert(Pin >= 0) con mensaje claro.
- No adivines límites por modelo (no hardcode de “max pin”).
- Comentarios cortos justificando ActiveLow y toggle.

ENTREGABLES
- Estructura mínima del proyecto ESP-IDF con componentes:
  - main/ (app_main en C++)
  - components/gpio_hal/ (tu HAL)
- Archivos mínimos:
  - components/gpio_hal/include/gpio_hal/gpio.hpp   (header-only)
  - components/gpio_hal/CMakeLists.txt
  - main/main.cpp (demo: blink y lectura input con vTaskDelay)
  - main/CMakeLists.txt (si aplica)
- En el ejemplo usa FreeRTOS: vTaskDelay(pdMS_TO_TICKS(500)).

FORMATO DE SALIDA (MUY IMPORTANTE)
1) Primero muestra el árbol de archivos.
2) Luego imprime el contenido COMPLETO de cada archivo, con separadores claros.
3) No agregues explicación fuera del código (solo comentarios dentro del código).
