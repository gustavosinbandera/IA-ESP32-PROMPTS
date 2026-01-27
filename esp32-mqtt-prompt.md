## PROMPT v0.1 — Generar componente MQTT robusto (ESP-IDF 5.4+) integrable con `wifi_sta` existente

Actúa como arquitecto senior de firmware para ESP32 usando ESP-IDF + FreeRTOS, orientado a producción.  
Genera un **NUEVO componente ESP-IDF** en **C++17** para conexión **MQTT robusta** (esp-mqtt), listo para integrarse en un proyecto que **YA TIENE** un componente Wi-Fi existente llamado `wifi_sta`.

### IMPORTANTE
- **NO ejecutes nada.** Solo genera el componente (árbol + contenido completo de archivos).
- El resultado debe ser apto para **copiar/pegar** dentro de `components/` en un workspace ESP-IDF y compilar.
- **NO recrees** ni modifiques el componente `wifi_sta`. Solo entrega el nuevo componente.

---

## CONTEXTO DEL PROYECTO
- Ya existe `components/wifi_sta/` y funciona. **NO lo recrees, NO lo dupliques.**
- El nuevo componente debe estar aislado como: `components/mqtt_client/` (o `mqtt_conn/`) con su propio:
  - `include/...`
  - `*.cpp`
  - `CMakeLists.txt`
  - `Kconfig`
  - `README.md` (del componente) o doc en `docs/`.
- El componente MQTT **NO debe asumir** cómo funciona internamente `wifi_sta`.  
  La app llamará `mqtt.start()` **solo cuando el Wi-Fi ya esté conectado** (IP válida), o cuando el sistema determine “network ready”.

---

## TARGET / VERSIONES (OBLIGATORIO)
- Target: ESP32
- ESP-IDF: **5.x compatible con 5.4**
- Stack: `esp_event` + `esp-mqtt` + FreeRTOS

### PITFALLS DE COMPATIBILIDAD (OBLIGATORIO — evita estos errores)
1) **C++ Standard real**
   - El componente debe compilar en **C++17** (no C++2b/gnu++2b).
   - En el `CMakeLists.txt` del componente:
     - `set_property(TARGET ${COMPONENT_LIB} PROPERTY CXX_STANDARD 17)`
     - `target_compile_options(${COMPONENT_LIB} PRIVATE -std=gnu++17 -fno-exceptions -fno-rtti)`
   - No asumas que el proyecto global ya forzó C++17.

2) **ESP-IDF 5.4 / esp-mqtt API**
   - **PROHIBIDO** usar campos que no existan en `esp_mqtt_error_codes_t` en IDF 5.4.
   - En especial, **NO usar**:
     - `event->error_handle->esp_transport_last_esp_err` (NO existe en 5.4)
   - Si necesitas razón de desconexión, usa solo lo disponible en 5.4:
     - `event->error_handle->esp_tls_last_esp_err`
     - `event->error_handle->esp_transport_sock_errno`
     - `event->error_handle->error_type`
     - `event->error_handle->connect_return_code` (cuando aplique)
   - La extracción de reason debe ser **defensiva** (null-checks) y devolver `int` simple.

3) **Separación header/cpp (evitar conflictos C/C++)**
   - Mantén el header público “ligero”.
   - **Evita** incluir headers pesados en headers públicos; colócalos en `.cpp`.
   - El `.cpp` puede incluir: `mqtt_client.h`, `esp_event.h`, `esp_log.h`, etc.

4) **Lifecycle determinista / no UAF**
   - El ctx de handlers vive hasta después de:
     - `unregister` + `stop` + `destroy`
   - **No uses heap propio** (`new/delete`) ni `virtual` ni RTTI ni exceptions.

---

## RESTRICCIONES NO NEGOCIABLES (C++ / arquitectura)
- No exceptions, no RTTI, no new/delete, no virtual.
- Error handling: devolver `esp_err_t` (nunca throws).
- Cero macros propias (solo macros oficiales de ESP-IDF si hace falta).
- Event handlers NO ejecutan lógica pesada: solo actualizan estado mínimo + señalizan (EventGroup/Queue/Timer).
- Sin loops ocupados: todo wait con timeout y/o eventos.
- Evitar UAF: lifecycle determinista (ctx válido hasta unregister+stop+destroy).
- PROHIBIDO guardar TaskHandle_t para notificar.

---

## REQUISITOS FUNCIONALES
### 1) Conexión MQTT
- Configurar:
  - broker URI
  - client_id
  - username/password opcionales
  - keepalive
  - clean session
  - LWT opcional
- Reconexión robusta:
  - backoff exponencial **con jitter** y límites (min/max).
  - reconexión mediante **Timer one-shot** (no reconectar dentro del handler).
- API mínima: `start()`, `stop()`, `is_connected()`, `last_disconnect_reason()`.

### 2) Suscripciones y Rx
- API `subscribe(topic, qos)`.
- Callback de mensajes recibidos:
  - **NO** ejecutar el callback del usuario dentro del handler de MQTT.
  - En el handler: encolar un evento Rx a una **Queue**.
  - Procesar en una **tarea interna** del componente (creada sin heap propio: usa `xTaskCreateStatic`).
  - La tarea llama al callback del usuario.

### 3) Publicación y Tx
- API `publish(topic, payload, qos, retain)` segura desde otras tareas.
- Opcional: outbox acotada (tamaño fijo) para publicar cuando reconecte.
  - Si implementas outbox, debe ser:
    - tamaño fijo
    - política clara: descartar o overwrite (configurable)
    - sin heap

### 4) Thread-safety
- Seguro llamar `publish/subscribe` desde otras tareas:
  - usa `mutex` o `queue` (sin TaskHandle_t).
- Evita deadlocks y operaciones pesadas en handler.

---

## CONFIGURACIÓN (Kconfig)
Agrega `Kconfig` con opciones (y defaults razonables):
- Broker URI (string)
- Client ID (string)
- Usuario (string opcional)
- Password (string opcional)
- Keepalive (int)
- Clean session (bool)
- Backoff min/max (ms)
- Tamaño de colas Rx/Tx
- Stack size de tarea Rx/Tx (si aplica)

Además:
- Permite override por API en runtime con `struct Config`,
  pero también funcione con defaults de `sdkconfig`.

---

## DISEÑO ESPERADO (SUGERENCIA)
- `components/mqtt_client/include/mqtt_client/mqtt_client.hpp` (API pública y tipos “ligeros”)
- `components/mqtt_client/mqtt_client.cpp` (implementación con headers pesados)
- `components/mqtt_client/CMakeLists.txt` (con **-std=gnu++17**, -fno-exceptions, -fno-rtti)
- `components/mqtt_client/Kconfig`
- `components/mqtt_client/README.md` (cómo integrarlo con `wifi_sta` existente)

Internamente:
- EventGroup para estado (CONNECTED/NEEDS_MANUAL, etc.)
- Timer one-shot para retry
- Queue Rx y tarea estática `xTaskCreateStatic` para ejecutar callback del usuario fuera del handler

---

## ENTREGABLES (MUY IMPORTANTE)
- NO ejecutes nada. Solo genera el componente.
- Entrega:
  1) Árbol de archivos **SOLO** del nuevo componente.
  2) Contenido COMPLETO de cada archivo (copy/paste-ready).
  3) Un snippet mínimo de `main/app_main.cpp` como ejemplo de uso (sin recrear el proyecto completo).
  4) Instrucciones claras de integración:
     - “copiar `components/mqtt_client/`”
     - qué poner en `main/CMakeLists.txt` `REQUIRES` (ej: `REQUIRES wifi_sta mqtt_client nvs_flash`)
     - orden recomendado: `wifi.begin()` -> `wifi.wait_has_ip()` -> `mqtt.start()`.

---

## AHORA: Genera el componente

(Genera el componente MQTT siguiendo TODO lo anterior.)

### Nota opcional (extra “a prueba de fallo”)
Si alguna API o campo de struct cambia entre IDF 5.x, usa solo APIs/fields documentados en IDF 5.4; si dudas, evita ese field y haz fallback.
