# VideoSystem

Plataforma autohosteable de mensajeria interna y videollamadas con LiveKit.

## Inicio local

1. Copiar `.env.example` a `.env` y cambiar las claves de LiveKit y credenciales sensibles.
2. Ejecutar `pnpm install`.
3. Ejecutar `docker compose up -d` y esperar a que PostgreSQL figure como `healthy`.
4. En una instalación nueva ejecutar `pnpm db:migrate`; para una base existente creada con `db:push`, marcar primero la baseline con `pnpm exec prisma migrate resolve --applied 0001_initial`.
5. Ejecutar `pnpm db:generate`.
6. Ejecutar `pnpm db:seed` para crear el admin y los usuarios de prueba.
7. Ejecutar `pnpm dev` y abrir http://localhost:3000.
8. Abrir http://localhost:8025 para consultar OTP y correos locales en Mailpit.

En desarrollo, las credenciales son `admin@videosystem.local` / `AdminVideo2026!`, `usuario1@videosystem.local` / `UsuarioUno2026!` y `usuario2@videosystem.local` / `UsuarioDos2026!`.

## Pruebas manuales

- Login: introducir credenciales, comprobar que sin OTP una recarga vuelve al login y que el código usado por segunda vez es rechazado.
- OTP: solicitar dos códigos; el primero debe dejar de funcionar y el segundo debe ser el único válido.
- Rate limiting: superar cinco intentos de login o OTP debe devolver `429`.
- Salas: crear una sala con usuario 1, invitar usuario 2 y comprobar que un usuario no invitado recibe `403`.
- Cámara (creador, usuario e invitado): denegar permisos, tapar la lente o seleccionar una fuente sin imagen y comprobar que no permite entrar. Durante la llamada, tapar la cámara más de cinco segundos o desconectarla debe cerrar la llamada con un aviso; volver a entrar requiere imagen nuevamente. Al salir de la vista, comprobar que se apagan cámara y micrófono.
- Llamada: abrir la misma sala en dos navegadores, verificar video remoto y enviar un mensaje desde la pestaña Chat.
- Reunión: programar una reunión con usuarios activos y comprobar que reciben el correo con enlace en Mailpit.
- Invitado externo: desde una sala elegir `Invitar`, ingresar un email sin cuenta, abrir su enlace personal, registrarse con ese mismo email, confirmar el correo y aprobar la cuenta desde Administración. Al completar el OTP debe acceder directamente a la llamada sin ver el dashboard ni el chat.
- Seguridad de invitación: comprobar que otro email no puede usar el token, que el mismo token no permite dos registros y que un simple enlace `?room=` no crea una cuenta `GUEST`.
- Salud: `GET /api/health` debe devolver `200` con PostgreSQL `ok`.
- Backup local: con PostgreSQL cliente instalado, ejecutar `pnpm db:backup` y comprobar un `.sql` nuevo en `backups/`.

## Comprobación de cámara

La aplicación comprueba fotogramas visibles y nuevos antes de entrar, vuelve a comprobarlos tras las esperas de permisos y conexión, y mantiene el control durante la llamada. No basta con aceptar permisos o tener una pista de video activa: se rechazan imágenes negras, uniformes y fuentes que dejan de entregar fotogramas. Una escena quieta con video actualizado sí es válida. La comprobación inicial tiene un máximo de ocho segundos; una vez validada, cinco segundos sin imagen visible provocan la desconexión. Apagar o retirar la cámara también cierra la llamada.

Los píxeles analizados permanecen en el navegador; esta comprobación no sube ni almacena imágenes adicionales al video de la llamada. Es una validación del cliente, no una prueba de presencia humana ni de cámara física: no detecta cámaras virtuales que emiten video válido ni protege contra un cliente modificado. Se necesita iluminación suficiente. En móviles, pasar la aplicación a segundo plano puede detener la cámara y causar la desconexión.

Ejecutar `pnpm test:camera` para las pruebas de regresión en Chrome/Chromium/Edge con video sintético, sin usar una webcam ni necesitar LiveKit o PostgreSQL. Si el navegador no se encuentra automáticamente, configurar `CAMERA_TEST_BROWSER` con su ruta. Las pruebas no sustituyen la comprobación manual con cámaras físicas y dos participantes en LiveKit.

## Estado y limitaciones conocidas

- Las cuentas no son publicas: un admin invita o habilita solicitudes pendientes.
- Las contrasenas se almacenan con bcrypt y las sesiones usan cookies HttpOnly firmadas.
- Las contrasenas deben cambiarse cada 30 dias; una cuenta vencida solo puede acceder al formulario de actualizacion desde Mi perfil.
- Los OTP nuevos se generan con aleatoriedad criptográfica, se almacenan con hash y se consumen una sola vez.
- La resolución de invitaciones comprueba expiresAt y es de solo lectura; el registro reclama la invitación una sola vez dentro de una transacción. El GET con token en query queda solo por compatibilidad mientras expiran los enlaces antiguos.
- Se conserva OTP porque las cuentas aún autentican con contraseña y no hay inicio de sesión federado de Tailscale que exija MFA para todas las rutas.
- Se conserva GUEST porque las invitaciones externas permiten entrar a personas que no pertenecen a la tailnet; la pertenencia a Tailscale no sustituye los permisos de sala.
- Las invitaciones nuevas llevan el token en el fragmento de la URL y lo canjean por POST, para que no aparezca en los logs del proxy ni en el historial de solicitudes del servidor. Los enlaces antiguos con `?invite=` siguen siendo aceptados temporalmente.
- El rate limit usa la IP de la petición o el último valor de X-Forwarded-For entregado por un proxy de confianza. Ignora X-Real-IP, que puede conservar un valor enviado por el cliente en Tailscale Serve. No crea fingerprints del navegador. Sin IP fiable, siguen activos los límites por cuenta, email y organizador.
- Si TRUST_PROXY=true, el proxy debe eliminar el X-Forwarded-For que envía el cliente y escribir la IP real; la app solo se publica a través del proxy y queda ligada a loopback.
- El rate limiting se persiste en PostgreSQL, por lo que se comparte entre réplicas; conviene vigilar el crecimiento de la tabla y ejecutar la retención periódicamente.
- El chat de llamada usa PostgreSQL como registro canónico y LiveKit solo distribuye en tiempo real el ID del mensaje guardado. Al reconectar se vuelve a cargar el historial; los IDs de cliente hacen idempotentes los reintentos.
- Las salas ad hoc y las reuniones nuevas reciben nombres opacos generados por el servidor. El nombre no concede acceso: cada token queda limitado a la sala y a los permisos del usuario.
- Las migraciones nuevas deben versionarse con `prisma migrate`; `db:push` queda reservado para prototipos locales.
- LiveKit corre dentro de la infraestructura propia. `--dev` es solo para desarrollo local.
- Los archivos no se habilitan dentro de llamadas. El módulo de Mensajes tampoco expone adjuntos hasta contar con un almacenamiento y análisis de seguridad dedicado.
- E2EE está habilitado para audio, video y datachannels de LiveKit. La app entrega a cada participante autorizado una clave distinta por sala, derivada de LIVEKIT_E2EE_SECRET. El backend de la aplicación conoce ese secreto; E2EE impide que el SFU de LiveKit lea el contenido, pero no protege frente al backend ni cifra el historial de chat guardado en PostgreSQL. El texto del chat se sirve por la API de la app; por LiveKit solo se distribuye el ID del mensaje.
- Las claves no tienen rotación automática por participante. La revocación expulsa al invitado y bloquea nuevos tokens, pero no borra una clave que ya recibió. Los mensajes persistidos en PostgreSQL siguen siendo legibles para la aplicación.

## Producción

Antes de publicar, valida la plantilla con pnpm validate:production --example, usa HTTPS, no expongas PostgreSQL y configura backups. No despliegues hasta probar la señalización y el transporte de medios desde los dispositivos previstos.

Genera LIVEKIT_E2EE_SECRET con un valor aleatorio de 32 bytes codificado en base64url. Por ejemplo, ejecuta node -e "console.log(require('node:crypto').randomBytes(32).toString('base64url'))" y copia el resultado al archivo de entorno de producción. Ese secreto no se versiona.

### Tailscale Serve

Mantén la app y LiveKit ligados a loopback. Configura estas variables en el archivo de producción:

    APP_URL=https://NODO.TAILNET.ts.net
    LIVEKIT_URL=wss://NODO.TAILNET.ts.net:7880
    LIVEKIT_ADMIN_URL=http://livekit:7880
    LIVEKIT_NODE_IP=100.x.y.z
    LIVEKIT_RTC_BIND_HOST=127.0.0.1

Con la infraestructura arriba, configura Serve:

    tailscale serve --https=443 3000
    tailscale serve --tls-terminated-tcp=7880 tcp://127.0.0.1:7880
    tailscale serve --tcp=7881 tcp://127.0.0.1:7881
    tailscale serve status

El primer endpoint publica la app por HTTPS. El segundo termina TLS para el WebSocket de LiveKit y reenvía TCP a loopback. El tercero publica el transporte TCP de WebRTC. Usa una ACL que permita a los participantes llegar a 443, 7880 y 7881. No uses Funnel.

### Caddy en la interfaz Tailscale

La app y la señalización de LiveKit siguen ligadas a loopback; Caddy termina TLS y reenvía HTTPS a 127.0.0.1:3000 y WSS a 127.0.0.1:7880. Configura LIVEKIT_URL con el nombre MagicDNS y el puerto que escucha Caddy. El certificado debe cubrir ese nombre.

Ejemplo conceptual de Caddy, reemplazando el nombre, la IP y las rutas del certificado:

    NODO.TAILNET.ts.net {
        bind 100.x.y.z
        tls /ruta/nodo.crt /ruta/nodo.key
        reverse_proxy 127.0.0.1:3000 {
            header_up X-Forwarded-For {http.request.remote.host}
            header_up X-Real-IP {http.request.remote.host}
        }
    }

    NODO.TAILNET.ts.net:7880 {
        bind 100.x.y.z
        tls /ruta/nodo.crt /ruta/nodo.key
        reverse_proxy 127.0.0.1:7880
    }

En este modo, configura LIVEKIT_RTC_BIND_HOST con la misma IP Tailscale de LIVEKIT_NODE_IP. El puerto 7881 de LiveKit queda accesible solo en esa IP para el transporte de medios. Caddy no reemplaza ese transporte. Si usas tailscale cert, automatiza la renovación e instalación de los archivos de certificado.

No configures un único PUBLISH_HOST para todos los servicios: eso también publicaría la app en la IP Tailscale y permitiría omitir el proxy. El Compose deja la app y la señalización en loopback; solo el puerto RTC puede ligarse a la IP Tailscale.

Con TRUST_PROXY=true, la aplicación toma la IP del último elemento de X-Forwarded-For y no confía en X-Real-IP. En la prueba local, Tailscale Serve eliminó el X-Forwarded-For enviado por el cliente y agregó la IP de Tailscale al final, pero conservó un X-Real-IP falso; la aplicación ignora esta última cabecera. El ejemplo de Caddy sobrescribe ambas cabeceras. La app queda publicada solo en loopback, de modo que los clientes no puedan omitir el proxy. Las cabeceras de identidad de Tailscale Serve no reemplazan las cuentas ni el OTP de esta aplicación.

### Decisiones de autenticación y privacidad

Se mantienen GUEST y OTP: el flujo de invitación admite personas externas a la tailnet y las cuentas siguen usando contraseña. No se asume que la conexión a Tailscale satisfaga el MFA de la cuenta.

E2EE cifra medios y datachannels de LiveKit entre participantes. La clave de cada sala se deriva del secreto de la aplicación y se entrega solo después de comprobar el acceso a la sala. El backend de la aplicación conoce esa clave; PostgreSQL conserva el historial de chat en claro para la app y el texto se consulta mediante su API, sin cifrado E2EE. Por LiveKit se distribuye solo el ID del mensaje. No se graban llamadas en el servidor.

El nombre de la sala se genera en el servidor para cada llamada nueva. El nombre no da permisos de acceso: el backend verifica la membresía antes de emitir un token de LiveKit. La conexión de medios se debe probar por separado del WebSocket, porque el signaling puede funcionar aunque ICE no establezca audio y video.

El pool de Prisma se fija inicialmente en 10 conexiones por proceso mediante DATABASE_URL. El máximo potencial depende de cuántas instancias de app, retención y migración se ejecuten; vuelve a calcularlo antes de escalar.

Antes de dar por aceptado Serve, prueba el WebSocket con el SDK y navegador reales: handshake, query del token sin registrarlo, llamada sostenida, reconexión, audio y video. Luego ejecuta el build y el servidor de producción y revisa la CSP efectiva, incluyendo connect-src para LIVEKIT_URL y worker-src para E2EE.
