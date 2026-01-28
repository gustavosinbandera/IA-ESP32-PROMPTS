Ahora que ya tenemos el prompt listo, el siguiente paso es copiarlo y pegarlo en una ventana de ChatGPT para que nos genere el proyecto completo.

En mi caso, yo tengo el prompt escrito y guardado en Visual Studio Code. Entonces, lo que hago es seleccionarlo completo, lo copio, voy a ChatGPT, lo pego tal cual, y lo envío. A partir de ahí, ChatGPT empieza a generar el árbol del proyecto y el contenido de todos los archivos.

Cuando ChatGPT termine de generar el proyecto, normalmente también nos va a dar una forma de descargarlo como un paquete, por ejemplo un archivo zip. En este punto, mientras se genera el paquete descargable, quiero aprovechar para explicarte la arquitectura que estamos implementando y por qué tiene sentido para un tutorial de MQTT con Node.js, una web básica y más adelante un ESP32.

Vamos a entender primero el panorama general. En MQTT siempre hay una idea central: el broker. El broker es el punto de encuentro. Los clientes no se hablan entre sí de forma directa; en vez de eso, cada cliente se conecta al broker, se suscribe a topics que le interesan, y publica mensajes en topics. El broker recibe los mensajes publicados y los distribuye a todos los clientes que estén suscritos a esos topics. Esto es el patrón publish y subscribe, o pub/sub.

En nuestro escenario de demostración, el broker es Mosquitto corriendo en Ubuntu, escuchando en el puerto 1883, que es el puerto por defecto de MQTT. Ese broker es la “pieza central” donde se conectan todos los clientes.

Ahora, ¿qué papel cumple el servidor Node.js que estamos generando con el prompt? Aquí viene lo interesante.

Este proyecto Node.js cumple tres roles al mismo tiempo, y cada uno está bien separado para que el código sea fácil de entender.

El primer rol es servir como servidor HTTP. Eso significa que Express responde a peticiones HTTP, expone endpoints de API, y también sirve archivos estáticos como el HTML, el JavaScript y el CSS de la interfaz web. En otras palabras, Node.js es el servidor web que te entrega la página que vas a abrir en el navegador.

El segundo rol es ser un cliente MQTT real. Node.js, usando la librería mqtt, se conecta al broker Mosquitto como un cliente más, igual que lo haría un ESP32, un teléfono, o una terminal usando mosquitto_pub y mosquitto_sub. En MQTT, todos esos son “clientes”. Node no es el broker; Node solo se conecta al broker.

Y el tercer rol es actuar como puente entre el mundo MQTT y el mundo web. Esto es clave. Un navegador, por defecto, no se conecta por MQTT tradicional al puerto 1883. Para que la web vea mensajes en tiempo real, necesitamos un canal de comunicación en tiempo real entre el servidor Node.js y el navegador. Y ahí es donde usamos Socket.IO.

Socket.IO nos da una capa de comunicación en tiempo real sobre el mismo servidor HTTP. La web se conecta al servidor y queda “escuchando” eventos, y el servidor puede “emitir” eventos hacia la web en el momento exacto en que pasan las cosas. Eso permite que cada mensaje MQTT que llegue al cliente Node.js se pueda mostrar inmediatamente en la interfaz web, sin tener que refrescar la página, y sin hacer polling.

Además, Socket.IO ya trae detalles prácticos que nos facilitan la vida en un tutorial: maneja reconexión automática, y usa un mecanismo de heartbeat con ping y pong para detectar conexiones caídas y mantener la sesión saludable. Esto es importante porque en tiempo real, lo primero que se rompe en el mundo real es la conectividad. Con Socket.IO, esa parte es más robusta desde el inicio.

En el lado MQTT, también aplicamos una idea parecida. La librería mqtt.js permite definir un período de reconexión automático. Si el broker se cae, o si la red falla, el cliente MQTT de Node vuelve a intentar conectarse cada cierto tiempo. Eso lo controlamos con una variable de entorno como MQTT_RECONNECT_MS, que se traduce en reconnectPeriod dentro del cliente. De nuevo, es una base simple, pero con un toque profesional, porque estamos pensando en fallos reales desde el principio.

Entonces, si lo resumimos en una frase, la arquitectura es esta.

Mosquitto es el centro de mensajería. Node.js se conecta a Mosquitto como cliente MQTT. La web se conecta a Node.js por Socket.IO. Y Node.js actúa como traductor: recibe mensajes MQTT y los re-emite a la web como eventos en tiempo real. Y también hace el camino inverso: cuando tú publicas un mensaje desde la web, ese comando llega a Node.js, y Node.js publica ese mensaje al broker como MQTT.

Esto nos permite ver algo muy poderoso en un tutorial: un solo broker MQTT puede tener muchos clientes distintos conectados al mismo tiempo. Por ejemplo, una consola con mosquitto_sub, otra consola con mosquitto_pub, un ESP32, y este servidor Node.js. Todos son clientes. Todos se conectan al mismo broker. Todos pueden participar en la red de topics.

Por eso en el guion hablamos de “puente”. Node.js no reemplaza el broker; el broker sigue siendo el centro. Node.js solo agrega una capa web para visualizar y controlar más fácil, especialmente para aprender.

Otro detalle que vas a notar cuando revises el proyecto es que hay una separación clara de responsabilidades.

Hay un archivo principal que arranca Express y monta Socket.IO. Hay un módulo para cargar configuración desde variables de entorno con dotenv. Hay un módulo dedicado al cliente MQTT, donde se maneja conexión, subscribe, publish y el buffer de mensajes. Y hay un módulo dedicado a la parte Socket, donde se maneja el broadcast, el snapshot inicial cuando alguien se conecta, y el envío de eventos como mqtt_status y mqtt_message.

Esta separación te ayuda por dos razones.

Primero, como tutorial, te permite explicar cada parte por separado sin mezclarlo todo en un solo archivo gigante.

Y segundo, como base profesional, te permite crecer después. Por ejemplo, más adelante podrías agregar autenticación, o podrías guardar mensajes en base de datos, o podrías publicar métricas, sin romper la estructura.

Ahora, algo importante: en este proyecto también aparece la idea de “buffer de mensajes”. Esto no es una base de datos. Es simplemente una lista limitada, por ejemplo los últimos cien mensajes, guardados en memoria. La razón es simple: cuando un navegador se conecta, tú quieres ver inmediatamente algo de contexto. Entonces, el servidor puede enviar un snapshot inicial con el estado actual y los últimos mensajes, para que la UI no arranque vacía. Después de ese snapshot, ya todo lo nuevo llega en tiempo real.

También se incluye validación mínima, por ejemplo validar que el topic no esté vacío, que el message no esté vacío al publicar, y que el payload no supere un tamaño máximo. Esto es importante en un server de test, porque aunque sea educativo, es buena práctica evitar que alguien mande un payload enorme y rompa el proceso por memoria o por rendimiento. Esa es la razón de variables como MESSAGE_MAX_BYTES.

Con esto, cuando ya aparezca el link de descarga del proyecto generado, el siguiente paso es descargarlo y preparar el entorno local.

Descargas el zip del proyecto, lo descomprimes en una carpeta de trabajo, y lo abres en un editor de texto. En mi caso uso Visual Studio Code.

Cuando lo tengas abierto, lo más importante es seguir las instrucciones del archivo README. En un proyecto bien armado, el README te guía paso a paso para instalar dependencias y ejecutarlo.

Generalmente el flujo es: instalar dependencias con npm, preparar el archivo .env a partir del .env.example, y luego levantar el servidor con npm start.

Cuando el servidor esté corriendo, vas a abrir un navegador y vas a ir a localhost en el puerto 3000. Ese puerto es configurable, pero por defecto usamos 3000.

Y aquí va un recordatorio clave.

Para que todo funcione, debes tener el broker MQTT corriendo y escuchando. Si aún no tienes el broker instalado o levantado, entonces te recomiendo ir al video anterior. En el video anterior instalamos Mosquitto, comprobamos el servicio, y ahí mismo dejamos los archivos y los comandos necesarios en el repositorio de GitHub, cuyo link está en los comentarios del video.

Volviendo a este video, cuando abras la web, lo primero que vas a ver es el estado del cliente MQTT. Si todo está bien configurado y el broker está arriba, vas a ver que el cliente Node se conecta al broker y la interfaz te muestra el estado como conectado.

Una vez confirmado que el cliente está conectado, vamos a hacer una prueba bien clara con dos terminales.

En la primera terminal vas a ejecutar un suscriptor, para escuchar un topic específico. La idea es que esa terminal se quede escuchando.

En la segunda terminal vas a publicar mensajes hacia ese mismo topic, y vas a observar que esos mensajes llegan.

Y lo más importante es esto: todo lo que pase a través del broker se va a ver reflejado en la página web, porque el cliente MQTT de Node recibe los mensajes, y los envía en tiempo real a la web.

Esto te permite verificar el sistema por varios caminos.

Puedes publicar desde la terminal y ver el mensaje llegar a la web.

Puedes publicar desde la web y ver el mensaje llegar a la terminal que está suscrita.

Puedes suscribirte desde la web a un topic nuevo y ver cómo los mensajes empiezan a aparecer apenas alguien publique en ese topic.

Y en el siguiente video, vamos a agregar un cliente más: el ESP32. El ESP32 se va a conectar al mismo broker, y va a publicar y suscribirse exactamente como cualquier cliente MQTT. Y como Node.js ya está conectado al broker y está conectado a la web, vas a ver los mensajes del ESP32 reflejados también en la interfaz.

Esa es la lógica completa del laboratorio.

Broker al centro, clientes MQTT alrededor, y un puente web para visualizar y controlar en tiempo real.

Y lo mejor es que este patrón es el que se usa en muchos sistemas IoT reales: un broker central, varios dispositivos y servicios conectados por pub/sub, y una capa de visualización en tiempo real para monitoreo y control.

Con esto ya tienes el contexto y el flujo de trabajo para el segundo tramo del tutorial: generar el proyecto desde el prompt, descargarlo, levantarlo, y validar el intercambio de mensajes con terminales, dejando listo el terreno para el ESP32.

Vamos a continuar con el siguiente paso: descargar el proyecto, abrirlo, y seguir el README para levantar el servidor y comprobarlo en el navegador.
