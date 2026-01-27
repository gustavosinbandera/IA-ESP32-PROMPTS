# Prompt final para generar `mqtt_quick.sh` (con test + arranque al boot) — corregido

Actúa como DevOps senior en Ubuntu.

Genera un SOLO archivo Bash llamado `mqtt_quick.sh` (contenido completo) para Ubuntu (20.04/22.04/24.04) que permita:
- `sudo ./mqtt_quick.sh install`
- `sudo ./mqtt_quick.sh uninstall`
- `sudo ./mqtt_quick.sh status`
- `sudo ./mqtt_quick.sh test`

## Objetivo

Tener listo un MQTT broker (Mosquitto) + herramientas cliente para pub/sub, con:
- Instalación simple por apt  
- Servicio corriendo y habilitado para arrancar automáticamente al boot  
- Desinstalación segura (solo lo que el script hizo)  
- Prueba rápida (test) sin colgarse  

## Qué debe hacer

### `install`

1) Verificar que el OS es Ubuntu leyendo `/etc/os-release` (si no, abortar).  
2) Detectar si ya están instalados `mosquitto` y `mosquitto-clients` ANTES de instalar.  
3) Instalar con `apt-get`:
   - `mosquitto`
   - `mosquitto-clients`
4) Habilitar y arrancar el servicio (para que quede on boot):
   - `systemctl enable mosquitto`
   - `systemctl start mosquitto`
5) Validar:
   - `systemctl is-active mosquitto`
   - Mostrar puerto con `ss -lntp | grep 1883` (sin fallar si no aparece)

### `status` (IMPORTANTE: debe ser robusto)

- Mostrar `systemctl status mosquitto --no-pager -l || true`  
- Mostrar si está enabled y active usando:
  - `systemctl is-enabled mosquitto` y `systemctl is-active mosquitto`
- **PROHIBIDO** implementar chequeos frágiles tipo “buscar en `systemctl list-unit-files` / `grep` / `awk` para decidir si existe el servicio”.  
  El comando `status` debe funcionar incluso si esas listas devuelven resultados inconsistentes.  
  Usa directamente `systemctl status/is-enabled/is-active` con manejo de error (`|| true` / exit codes).

### `test`

Prueba local rápida SIN colgarse:
- Ejecutar un `mosquitto_sub` en background con `timeout 3` escuchando `test/quick`
- Publicar con `mosquitto_pub` un mensaje “hello”
- Mostrar si se recibió el mensaje (simple, sin lógica complicada)

### `uninstall` (seguro y simple)

Debe desinstalar SOLO lo que el script instaló, y no dañar Ubuntu:

1) Guardar estado en `/var/lib/mqtt_quick/state` (o similar) con:
   - si los paquetes eran preexistentes o los instaló el script
   - si el servicio estaba enabled antes del install (preexistente)
2) Detener el servicio si existe:
   - `systemctl stop mosquitto || true`
3) Restaurar estado de boot:
   - Si el servicio NO estaba enabled antes y el script lo habilitó, entonces hacer `systemctl disable mosquitto || true`
   - Si ya estaba enabled antes, dejarlo enabled
4) Remover paquetes SOLO si el script los instaló (no preexistentes):
   - `apt-get remove --purge -y mosquitto mosquitto-clients`
   - `apt-get autoremove --purge -y`
5) Borrar el directorio/archivo de estado del script.

## Requisitos de simplicidad / robustez

- `set -euo pipefail`
- Funciones claras: `install()`, `uninstall()`, `status()`, `test()`, `usage()`, `require_root()`, `log()`
- Mensajes cortos y claros (script no debe lucir complicado)
- No Docker, no snap, no repos externos
- No tocar configuraciones avanzadas; dejar mosquitto default

## Salida requerida

1) Entrega el contenido completo de `mqtt_quick.sh` en un bloque de código.  
2) Luego, 4 líneas de uso:
   - `chmod +x mqtt_quick.sh`
   - install / status / test / uninstall
