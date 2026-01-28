Actúa como un desarrollador senior Full-Stack (Node.js).
Tu objetivo es producir un proyecto simple, claro y profesional (base para crecer después), sin sobre-ingeniería.

Necesito que generes un proyecto completo en Node.js que sirva como “servidor de test” para demostrar:
Node.js (cliente MQTT) ↔ Broker MQTT en Ubuntu ↔ ESP32 (cliente MQTT)

STACK / ESTILO DE CÓDIGO (IMPORTANTE)
- Node.js 18+
- Usar CommonJS (require/module.exports). NO ESM. No usar "type":"module".
- JavaScript simple (NO TypeScript).

OBJETIVO
- Implementar un servidor HTTP con Express.
- Implementar un cliente MQTT (librería `mqtt`) que se conecte al broker MQTT (Mosquitto) en Ubuntu.
- Exponer una página web simple con Bootstrap (sin SPA) que permita:
  1) Ver el estado de conexión del cliente MQTT.
  2) Suscribir el cliente MQTT a cualquier topic escrito por el usuario.
  3) Publicar mensajes MQTT a cualquier topic escrito por el usuario.
  4) Renderizar en tiempo real los mensajes MQTT recibidos (topic + payload + timestamp).
  5) Botón “Clear” del panel de mensajes y opción “Auto-scroll” (checkbox).

RESTRICCIONES (tutorial + base profesional)
- Código claro y fácil de leer (nada de patrones complejos).
- Proyecto modular: separar responsabilidades en archivos pequeños.
- Frontend NO SPA: solo HTML + JS mínimo usando Bootstrap para UI.
- Sin base de datos.
- Comentarios cortos y útiles (estilo tutorial).
- Configuración por variables de entorno con `.env` usando dotenv.
- Buenas prácticas mínimas: validación de inputs, manejo de errores consistente, logs simples.
- NO implementar unsubscribe por ahora (fuera de alcance del tutorial).

DEPENDENCIAS (mínimas)
- express
- mqtt
- dotenv
- socket.io
- (Opcional) nodemon como devDependency para modo dev

FRONTEND UI (Bootstrap)
- Usar Bootstrap 5 via CDN (sin build tools).
- Evitar CSS complejo: solo `public/styles.css` para ajustes mínimos (dark suave, tamaños, scroll).
- UI moderna y legible usando Bootstrap:
  - grid (row/col), cards, forms, buttons, badges, alerts/toasts, list-group.

STREAMING AL FRONTEND (IMPORTANTE)
- Usar Socket.IO para streaming en tiempo real al navegador.
- El frontend debe conectarse con `io()` usando el script servido por el backend:
  - `<script src="/socket.io/socket.io.js"></script>`
- Explica Socket.IO brevemente en README (por qué es práctico para tiempo real y que trae reconexión + ping/pong keepalive).

CONFIGURACIÓN (.env)
- El broker MQTT ya corre en Ubuntu (ej: Mosquitto) en 1883.
- El proyecto debe leer estas variables desde `.env` con defaults razonables:
  - HTTP_PORT=3000
  - MQTT_BROKER_URL=mqtt://localhost:1883
  - MQTT_USERNAME= (opcional)
  - MQTT_PASSWORD= (opcional)
  - MQTT_CLIENT_ID= (opcional; si falta, generar "node-test-<timestamp>")
  - MQTT_RECONNECT_MS=2000 (opcional)
  - MESSAGE_BUFFER_SIZE=100 (opcional; últimos N mensajes en memoria)
  - MESSAGE_MAX_BYTES=4096 (opcional; límite de payload entrante/saliente)

FUNCIONALIDAD DEL BACKEND
0) Middlewares base (EXPRESO)
- Configurar JSON body con límite razonable:
  - `app.use(express.json({ limit: '16kb' }))` (o equivalente)
- AUN ASÍ validar también el límite MESSAGE_MAX_BYTES a nivel lógico en publish.

1) Express
- GET /api/health  => JSON { ok: true, timeISO: "...", uptimeSec: number }
- GET /api/status  => JSON { mqttConnected, brokerUrl, clientId, subscriptions: string[], bufferSize, maxBytes }
- Servir / (página principal)
- Servir estáticos desde /public

2) Socket.IO (Realtime)
- Montar Socket.IO sobre el mismo servidor HTTP (usar `http.createServer(app)` + `new Server(server)`).
- Eventos emitidos desde servidor a web:
  - `mqtt_status`   payload: { mqttConnected, timeISO }
  - `mqtt_message`  payload: { topic, payloadText, payloadBase64, qos, retain, timeISO }
  - (Opcional recomendado) `snapshot` payload: { status, messages: [...] }
- Al conectar un cliente Socket.IO:
  - enviar “snapshot inicial”:
    - status actual
    - últimos mensajes del buffer
  - Preferencia: usar evento `snapshot` para enviar todo junto.
  - Si no usas `snapshot`, envía status y luego una ráfaga de `mqtt_message` (pero mantén el código simple).
- Manejar desconexiones (logs simples).

3) API para la web (REST)
- POST /api/subscribe
  body JSON: { topic: "home/test", qos?: 0|1|2 }
  respuesta: { ok: true, topic, qos, alreadySubscribed?: boolean }
  reglas:
   - Si el topic ya estaba suscrito (Set), no re-suscribir; responder alreadySubscribed=true.

- POST /api/publish
  body JSON: { topic: "home/test", message: "hola", qos?: 0|1|2, retain?: boolean }
  respuesta: { ok: true, topic }

  reglas:
   - Si MQTT NO está conectado: retornar 503 con { ok:false, error:"MQTT client not connected" }
   - Validar: topic no vacío, message no vacío
   - Validar tamaño message <= MESSAGE_MAX_BYTES (si excede => 413 o 400 con mensaje claro)

- Validaciones mínimas:
  - topic no vacío, string
  - message no vacío para publish
  - límite MESSAGE_MAX_BYTES
- Errores consistentes:
  - responder JSON { ok:false, error:"..." } con códigos HTTP adecuados.

4) MQTT Client
- Conexión con mqtt.js usando reconexión automática (reconnectPeriod = MQTT_RECONNECT_MS).
- Logs simples: connect, reconnect, close, error, offline.
- Mantener:
  - Set de subscriptions activas
  - Buffer fijo (últimos MESSAGE_BUFFER_SIZE mensajes)
- Al recibir mensajes MQTT:
  - Si payload parece UTF-8 imprimible, setear payloadText; si no, payloadText="(binary)"
  - Siempre incluir payloadBase64
  - Emitir evento a Socket.IO (`mqtt_message`)
- Al cambiar estado de conexión MQTT:
  - Emitir evento `mqtt_status` a Socket.IO

DISEÑO DE ESTRUCTURA (simple pero profesional)
- package.json
- README.md
- .env.example
- .gitignore
- src/
  - server.js              (bootstrap express + static + routes + http server + socket.io)
  - config.js              (dotenv + defaults + export config)
  - routes/
    - api.js               (health/status/subscribe/publish)
  - mqtt/
    - mqttClient.js        (connect + subscribe/publish + eventos)
  - socket/
    - socketHub.js         (gestiona clientes socket + broadcast + snapshot)
  - utils/
    - validators.js        (validación topic/message + límites)
    - logger.js            (logger mínimo con prefijo + timestamp)
- public/
  - index.html             (Bootstrap UI)
  - app.js                 (JS mínimo: socket.on + fetch POST + render)
  - styles.css             (ajustes mínimos)

FRONTEND (Bootstrap UI requerida)
- index.html:
  - Incluir Bootstrap 5 CDN (CSS y opcional JS bundle si lo usas para toasts).
  - Incluir Socket.IO client:
    - `<script src="/socket.io/socket.io.js"></script>`
  - Layout:
    - Header con título “MQTT Test Server”
    - Card Status con indicador verde/rojo + broker URL + clientId (badge de estado)
    - Card Subscribe: topic + qos + botón
    - Card Publish: topic + textarea message + qos + retain + botón
    - Card Messages: list-group con scroll
      - botón Clear
      - checkbox Auto-scroll
    - Un toast o alert Bootstrap para errores (reutilizable).
  - Responsive:
    - 2 columnas en desktop (controles izquierda, mensajes derecha)
    - apilado en móvil

- app.js:
  - Conectar Socket.IO: `const socket = io();`
  - Escuchar:
    - `socket.on('mqtt_status', ...)` => actualizar indicador
    - `socket.on('mqtt_message', ...)` => append mensaje al panel
    - (si implementas) `socket.on('snapshot', ...)` => render status + mensajes iniciales
  - fetch POST para /api/subscribe y /api/publish
  - Renderizar mensajes como list-group-item o cards con:
    - hora (timestamp)
    - topic (badge)
    - payload (pre/code)
  - Auto-scroll opcional y Clear funcional

README.md (didáctico)
- Qué es este proyecto (servidor de test educativo)
- Requisitos: Node 18+
- Pasos:
  1) npm install
  2) cp .env.example .env
  3) editar MQTT_BROKER_URL si hace falta
  4) npm start (y opcional npm run dev)
  5) abrir http://localhost:3000
- Pruebas con Mosquitto:
  - mosquitto_sub -h localhost -t "home/test"
  - mosquitto_pub -h localhost -t "home/test" -m "hola desde terminal"
- Integración conceptual con ESP32: Node es otro cliente MQTT.
- Socket.IO en 3–5 líneas: qué es, por qué es práctico, reconexión + keepalive integrados.

SALIDA (formato de respuesta)
- Entrega el árbol del proyecto y el CONTENIDO COMPLETO de cada archivo.
- No omitas archivos.
- Todo debe quedar listo para copiar/pegar y ejecutar.

AL FINAL
- Después de mostrar el contenido completo, genera un “paquete descargable” (zip) del proyecto con el nombre:
  mqtt-node-test-server.zip
- Incluye instrucciones claras para ejecutar el zip.

IMPORTANTE
- Mantén el código simple pero con “toque senior”: nombres buenos, estructura limpia, validaciones, manejo de errores básico, sin complejidad innecesaria.
