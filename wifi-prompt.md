Actúa como arquitecto senior de firmware para ESP32 usando ESP-IDF + FreeRTOS, orientado a producción.
Genera un proyecto ESP-IDF completo (componente + demo) para Wi-Fi STA con reconexión robusta usando C++17
y templates (policies), listo para integrarse luego con AWS IoT.

IMPORTANTE
- NO ejecutes nada. Solo genera el proyecto (árbol + contenido completo de archivos).
- El resultado debe ser apto para copiar/pegar en un workspace ESP-IDF y compilar.

CONTEXTO
- Target: ESP32
- ESP-IDF: 5.x (compatible con 5.4). No uses APIs removidas en 5.x.
- Stack: esp_netif + esp_event + esp_wifi + FreeRTOS
- Objetivo: Conectar a AP (STA), reconectar con backoff, exponer estado correcto a la app (conectado = IP válida).

RESTRICCIONES NO NEGOCIABLES
- No exceptions, no RTTI, no new/delete, no virtual
- Error handling: esp_err_t (nunca throws)
- Cero macros propias (solo macros oficiales de ESP-IDF si hace falta)
- Los event handlers NO ejecutan lógica pesada: solo actualizan estado mínimo + señalizan (EventGroup/Timer )
- Sin loops ocupados: todo wait con timeout y/o eventos
- Evitar UAF: el ctx de handlers debe vivir hasta después de  unregister (lifecycle determinista)
- PROHIBIDO guardar TaskHandle_t para notificar (no xTaskNotify a handles que puedan morir)

COMPATIBILIDAD Y PITFALLS (OBLIGATORIO)
A) Headers y tipos ESP-IDF (evitar conflictos C/C++):
- En headers públicos NO forward-declare typedefs de ESP-IDF.
- wifi_sta.hpp SOLO puede incluir:
  <cstdint>, <cstring> (si hace falta),
  "esp_err.h",
  "esp_netif_types.h",
  "freertos/FreeRTOS.h",
  "freertos/event_groups.h",
  "freertos/timers.h"
- PROHIBIDO incluir en headers públicos: esp_wifi.h, esp_event.h, esp_netif.h, esp_log.h, esp_system.h (van solo en .cpp).

B) IDF 5.x:
- NO usar esp_wifi_set_auto_connect() (no está en IDF 5.4).
- Reconexión debe ser tuya (RetryPolicy + Timer one-shot).
- Si necesitas condicionar por versión, usa esp_idf_version.h y macros oficiales ESP_IDF_VERSION / ESP_IDF_VERSION_VAL (sin macros propias).

C) esp_wifi_set_config requiere puntero mutable:
- Si llamas esp_wifi_set_config(WIFI_IF_STA, wifi_config_t*), debes copiar a stack mutable.

D) Netif y event loop idempotentes:
- init_event_loop_once() e init_netif_once() deben aceptar ESP_ERR_INVALID_STATE como OK.
- ensure_sta_netif(injected_or_null) DEBE:
  1) si injected != nullptr -> usarlo.
  2) si injected == nullptr -> intentar reusar con:
     esp_netif_get_handle_from_ifkey("WIFI_STA_DEF")
  3) solo si no existe -> crear con esp_netif_create_default_wifi_sta()
- PROHIBIDO crear duplicados de la netif default.

E) Evitar “heavy types” en template header:
- WifiStaManager (template) NO debe almacenar esp_event_handler_instance_t en el header.
- Usa handles opacos en el header, por ejemplo:
  using handler_handle_t = void*;  // opaco
  El backend .cpp será el único que incluya esp_event.h y traduzca internamente.

F) Credenciales:
- v0.1: StaticCredentials (const char*).
- Debes validar longitudes en runtime antes de construir wifi_config_t; si exceden tamaños, retornar ESP_ERR_INVALID_ARG.

ARQUITECTURA (OBLIGATORIA)

1) Backend único (IMPLEMENTADO EN wifi_sta.cpp; único que incluye headers “pesados” de IDF)
struct EspIdfWifiBackend {
  // netif/event loop
  static esp_err_t init_event_loop_once(); // idempotente (ESP_ERR_INVALID_STATE => OK)
  static esp_err_t init_netif_once();      // idempotente (ESP_ERR_INVALID_STATE => OK)
  static esp_netif_t* ensure_sta_netif(esp_netif_t* injected_or_null); // ver reglas arriba

  // wifi driver
  static esp_err_t init_wifi();
  static esp_err_t set_sta_config_from_ssid_pass(const char* ssid, const char* pass); // construye wifi_config_t mutable y llama esp_wifi_set_config
  static esp_err_t start();
  static esp_err_t connect();
  static esp_err_t disconnect();
  static esp_err_t stop();
  static esp_err_t deinit_wifi();

  // handlers (solo en .cpp usar esp_event_handler_instance_register/unregister)
  using handler_handle_t = void*; // opaco hacia el header
  static esp_err_t register_handlers(void* ctx, handler_handle_t* out_wifi_h, handler_handle_t* out_ip_h);
  static esp_err_t unregister_handlers(handler_handle_t wifi_h, handler_handle_t ip_h);
};

2) Policies (templates)
CredentialStorePolicy:
- API: static const char* ssid(); static const char* password();
- v0.1: StaticCredentials (const char*)

RetryPolicy:
- API:
  static bool is_permanent(int wifi_reason);
  static bool should_retry(int wifi_reason, int attempt);
  static TickType_t backoff_ticks(int attempt);
- Debe clasificar razones permanentes vs transitorias.
- En permanentes: NO programar auto-retry y exponer estado “needs_manual_intervention”.

NotifyPolicy (default EventGroup; sin heap)
- API:
  void on_connected();
  void on_disconnected(int reason);
  void on_got_ip(const esp_netif_ip_info_t& ip);
  void on_lost_ip();
- Debe operar solo con EventGroup y datos triviales.

3) Clase principal (template; definida en wifi_sta.hpp)
template<class Backend, class CredentialStore, class RetryPolicy, class Notifier>
class WifiStaManager {
public:
  esp_err_t begin(esp_netif_t* injected_sta_netif = nullptr); // sin task interna
  esp_err_t end(); // cancela timer, unregister, stop/deinit, limpia flags y bits

  bool has_ip() const;            // true solo si GOT_IP y no LOST_IP
  bool is_wifi_up() const;        // true si driver started (aunque sin IP)
  int last_disconnect_reason() const;

  bool wait_has_ip(TickType_t timeout_ticks); // espera bit en EventGroup (sin busy wait)
  esp_err_t request_connect();    // fuerza intento (si estado permite)
  esp_err_t request_disconnect(); // desconectar explícito

private:
  // Estado mínimo: flags + attempt count + last reason
  // Recursos estáticos (sin heap propio): StaticEventGroup_t + StaticTimer_t
  // Handles opacos de handlers: typename Backend::handler_handle_t
  // Reintento: programar timer one-shot en DISCONNECTED (no reconectar dentro del handler)
};

EVENTOS QUE DEBE MANEJAR (OBLIGATORIO)
- WIFI_EVENT_STA_START        -> marcar wifi_up; permitir connect fuera del handler
- WIFI_EVENT_STA_DISCONNECTED -> limpiar has_ip + bit; guardar reason; aplicar RetryPolicy; si retry, programar timer
- IP_EVENT_STA_GOT_IP         -> has_ip=true; set bit; Notifier.on_got_ip + Notifier.on_connected
- IP_EVENT_STA_LOST_IP        -> has_ip=false; clear bit; Notifier.on_lost_ip

MEMORIA / LIFECYCLE (OBLIGATORIO)
- EventGroup: xEventGroupCreateStatic
- Timer: xTimerCreateStatic (one-shot)
- end():
  - detener/cancelar timer
  - disconnect/stop wifi
  - unregister handlers
  - deinit wifi
  - limpiar flags y bits
- begin() determinista: init->netif->wifi init->set config->register handlers->start->connect
- Error-path: rollback limpio (no dejar handlers registrados ni timer activo)

ENTREGABLES
Estructura mínima como componente ESP-IDF:
- components/wifi_sta/
  - include/wifi_sta/wifi_sta.hpp
  - wifi_sta.cpp
  - CMakeLists.txt
- main/main.cpp demo:
  - usa StaticCredentials
  - llama begin()
  - wait_has_ip con timeout
  - log en .cpp/main: GOT_IP / LOST_IP / DISCONNECTED reason
  - loop con vTaskDelay(pdMS_TO_TICKS(...))

DOCUMENTACIÓN OBLIGATORIA (NUEVO)
- Crear un archivo Markdown: docs/WIFI_STA.md (o components/wifi_sta/WIFI_STA.md).
- Debe explicar el código “parte por parte” para que un lector se sumerja y lo entienda:
  1) Overview y objetivos
  2) Arquitectura: Backend + Policies + Manager
  3) Flujo de begin()/end() y rollback de error-path
  4) Manejo de eventos (STA_START, DISCONNECTED, GOT_IP, LOST_IP)
  5) Reconexión: RetryPolicy + Timer one-shot
  6) Notificaciones: EventGroup bits y cómo esperar conexión (wait_has_ip)
  7) Reuso/creación de netif y por qué es idempotente
  8) Limitaciones v0.1 y próximos pasos (NVS provisioning, AWS IoT)
- Debe incluir diagramas de flujo embebidos en Markdown usando Mermaid (no imágenes externas):
  - Diagrama de flujo de begin()
  - Diagrama de flujo de DISCONNECTED -> decisión retry -> timer -> connect
  - Generar descargable


