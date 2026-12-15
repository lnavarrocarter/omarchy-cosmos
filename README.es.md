# Cosmos

**Una escena espacial viva en pixel art para [Omarchy](https://omarchy.org), que recorre todos tus monitores como un
solo panorama.**

[English](README.md) · [Sitio web](https://lnavarrocarter.github.io/omarchy-cosmos/)

![Cosmos en tres monitores: el perro sale a pelear contra piratas, y luego el planeta se sobrecarga y la estación lo alumbra con su reflector](docs/three-screens.gif)

Una sola simulación mueve todas las pantallas. Rocas, gatos espaciales, satélites y cometas conservan su impulso al
pasar de un monitor a otro y se curvan con la gravedad del planeta. Un astronauta náufrago vive en una isla flotante con
un gato y un perro. Cada pocos minutos ocurre una historia corta en algún punto del panorama: hay 107.

![Un monitor: el gato persigue al perro en la isla, con el planeta y la estación como compañeros](docs/one-screen.gif)

## Instalación

```bash
omarchy plugin add https://github.com/lnavarrocarter/omarchy-cosmos --enable
```

Cuando pregunte dónde poner el widget de la barra, elige una sección u omítelo: la escena no lo necesita.

Para el aspecto completo (paleta, bordes de nebulosa, animaciones y vidrio esmerilado), instala también el tema:

```bash
omarchy theme install https://github.com/lnavarrocarter/omarchy-cosmos-theme
```

La escena se dibuja en la capa del escritorio, bajo tus ventanas, y deja pasar los clics al escritorio.

**Requisitos.** Omarchy 4 (probado en 4.0.0-alpha), Hyprland y `python3`. Opcional: `nvidia-smi` o una GPU AMD para
leer el uso de la GPU.

**Actualizar y quitar.**

```bash
omarchy plugin update lnavarrocarter.cosmos
omarchy plugin remove lnavarrocarter.cosmos
```

## Qué hay en pantalla

Las zonas se asignan a los monitores de izquierda a derecha:

| Monitores | Zonas |
| --- | --- |
| 1 | la isla |
| 2 | planeta, isla |
| 3 | planeta, isla, estación |
| 4 o más | planeta, isla al centro, estación en el último y cielo abierto entre medio |

- **Planeta**: un gigante gaseoso con anillos y lunas en órbita.
- **Isla**: el astronauta, el gato y el perro se turnan en escenas: pescan estrellas, saludan a un transbordador,
  duermen junto al fuego, el gato persigue un pez, miran las estrellas.
- **Estación**: una rueda que gira y un hábitat con tripulación que pasa por las ventanas. De vez en cuando atraca un
  transbordador.

Cada episodio solo ocurre donde existe su zona: con una pantalla verás los de la isla y los del cielo.
Para dejar Cosmos solo en algunos monitores, ponlos en `monitors`.

![Dos monitores: un ovni abduce una vaca junto al planeta que gira](docs/two-screens.gif)

### Episodios

107 historias cortas. Se juegan como un mazo de cartas: una vuelve solo después de que la mayoría de las que
pueden salir en ese momento tuvo su turno, y Cosmos recuerda lo que salió en `~/.config/cosmos/episodes.json`,
así que reiniciar no vuelve a barajar.

- Un ovni abduce una vaca.
- El perro se escapa a pelear contra piratas mientras el astronauta duerme.
- Una pizza llega en scooter.
- Una ballena, un dragón, un pato de goma gigante.
- Un agujero de gusano, un eclipse de verdad, luciérnagas que forman la hora.

Algunas dependen de la fecha o de la hora: un trineo en diciembre, un barco fantasma en octubre, fuegos artificiales en
Año Nuevo, cueca para el 18, un gallo al amanecer.

El escenario participa: el viento dobla la palmera y las ventanas de la estación se ponen en modo fiesta.

- **Haz clic** en la isla para un episodio al azar, o en el perro, el gato o el astronauta para una reacción suya.
- **Arrastra** una roca y lánzala: mantiene la velocidad del puntero hasta que la gravedad y el roce la frenan.
- **Tu computador** cambia el clima:
  - la CPU trae tormentas y auroras al planeta;
  - la RAM espesa el campo de asteroides;
  - la GPU acelera la rueda de la estación.
- **Tu equipo vive en el planeta** (`planetMachine`, activo por defecto): cuanto más lleno está el disco de tu carpeta
  personal, más avanzan los casquetes polares, y casi lleno (90 %) su borde se agrieta y brilla; la RAM en uso trae
  nubes (hasta diez); una CPU ocupada hace girar el planeta hasta tres veces más rápido y adelanta sus grandes momentos
  (tormentas, erupciones, géiseres). Tu diseño no cambia: en otro equipo, el mismo planeta vive distinto. El tooltip del
  cartel y el Studio dicen qué está haciendo cada parte.
- **Ciclo del día**: el sol cruza el panorama entre `sunrise` y `sunset`, y de noche la luna muestra su fase real. Cada
  hora pasa un cohete con la hora.
- **Salvapantallas**: después del tiempo `idle.screensaver` de Omarchy, la escena cubre todas las pantallas con un reloj
  y los episodios se encadenan.
  - El salvapantallas de terminal de Omarchy aparece al mismo tiempo. Apágalo con `omarchy toggle screensaver` si
    prefieres Cosmos.
  - Para verlo ahora: `omarchy-shell lnavarrocarter.cosmos preview`.

## Cosmos Studio: hazlo tuyo

Haz clic derecho en el widget de la barra, o ejecuta `omarchy-shell lnavarrocarter.cosmos studio`. Se abre una tarjeta
sobre la escena en vivo, y cada cambio se ve en el momento:

- **Escena**: activa o desactiva cada animación (episodios, cometas, warp, sol y luna, el cohete de la hora, lanzar
  rocas, clima), cada cuánto hay episodios, cuántas rocas, gatos y satélites flotan, el salvapantallas y los cuadros por
  segundo.
- **Qué se ve**: cuáles aparecen entre el planeta, tu mini planeta y la estación, y el protagonista: con una o dos
  pantallas el protagonista se ve grande y los demás se suman chicos a un lado, así una sola pantalla puede tenerlos a
  los tres.
- **Casa, estación y planeta**: dónde vive el náufrago (una isla, un planetoide con casita y árbol, un castillo
  flotante o una nave); la estación espacial (clásica, un gran **toro** que gira, una **aguja** con alas solares y
  hangar, o una **ciudadela** hexagonal), todas con lanzaderas que llegan y salen y tripulación en caminata espacial; y
  el planeta: diez estilos (con anillos, tormenta, amatista, hielo, lava, océano, desierto, tóxico, cristal y **Forja
  Rota**, un mundo-máquina con un anillo artificial roto, satélites, estaciones, naves nodriza, un ascensor espacial,
  torretas que derriban chatarra y trozos de corteza que se desprenden en las fisuras y derraman sus mares), anillos sí
  o no, o **uno creado desde tu propia descripción**. Cada planeta tiene **carácter**: su relieve (de grandes
  continentes a archipiélagos), turbulencia, atmósfera, cómo se inclinan, abren y ensanchan sus anillos, hasta tres
  rasgos propios (cráteres, volcanes, una gran grieta, ciudades, tormentas, auroras, una lunita), un ánimo (tranquilo,
  vivo, salvaje: qué tan rápido vive) y una frase de leyenda. La IA los elige; el Studio te deja ajustarlos a mano.
  **Guardar y compartir**: una galería de hasta 12 planetas (los que
  crea la IA se guardan solos) y **Copiar código**, un código `cosmos-planet:1:…` con el diseño del planeta para pegarlo
  donde quieras; al pegarlo de vuelta sale el mismo planeta, revisado como cualquier otro, así que un código no puede
  traer nada más que un planeta.
- **Personajes**: colores del traje, visor y detalle del astronauta, del gato, del perro y del transbordador. Los
  episodios también los usan.
- **Casa, estación y planeta** incluye también **memoria y proyectos**: la escena de memoria, las lunas de proyectos y
  cuántas, y la carpeta de proyectos.
- **Flota**: la flota de agentes opcional; si muestra también los agentes inactivos, cuántos hangares propios antes de
  que los demás compartan uno, **naves que se desgastan** (cuanto más plan gasta un agente, más maltratada su nave; con
  el tanque lleno brilla como nueva) y, por agente (los cuatro de siempre y cada uno de omarchy.agents), la forma de su
  nave, su color y si aparece.
- **IA**: lo que hay en este equipo (agentes de programación de omarchy.agents y sus CLI en el `PATH`, sin ejecutarlos;
  el Workbench Hub; Ollama y sus modelos; si hay clave de API de Claude, sin leerla), que `agents_detect.py` busca cada
  vez que se abre el Studio, y **Configurar automáticamente**, que muestra lo que cambiaría antes de aplicarlo. Después,
  quién crea tus planetas (automático, tus agentes vía Hub, un modelo local, Claude con clave o sin IA), cada uno marcado
  como disponible o con el motivo, y el motor que de verdad se usaría ahora. Opciones avanzadas: agente y workspace del
  Hub, modelo y dirección de Ollama, y Claude con clave y su modelo.

### Planetas desde una descripción

Escribe algo como "un mundo helado azul con anillos rosados" y presiona *Crear planeta*, o ejecuta
`omarchy-shell lnavarrocarter.cosmos planet "un mundo helado azul con anillos rosados"`. El modelo solo elige
parámetros (estilo, colores, anillos, un nombre); Cosmos dibuja el pixel art y revisa cada valor antes de usarlo.
Motores, del mejor al más simple:

| Motor | Qué necesita | Privacidad |
| --- | --- | --- |
| Workbench Hub | activarlo en el Studio (pestaña IA), el Hub funcionando y el plugin Coordination (`local.coordination`); usa las suscripciones de tus agentes | la descripción va al agente que ejecuta el Hub, como tarea de solo lectura en su historial |
| CLI de tus agentes (sin Hub) | Claude Code, Codex o Copilot instalados y con sesión; se usan con **Mis agentes** elegido, o en automático si lo permites en el Studio. En automático elige el que tiene más plan libre (omarchy.agents) y respeta una reserva del 20 % | la descripción va a ese agente, que corre sin herramientas (Codex: sandbox de solo lectura) en una carpeta temporal vacía que se borra; usa tu suscripción |
| Claude | activarlo en el Studio, `pip install anthropic` y una clave en `ANTHROPIC_API_KEY`, `~/.config/cosmos/anthropic-key` o un perfil de `ant auth login` | la descripción se envía a Anthropic |
| Ollama | un [Ollama](https://ollama.com) local con cualquier modelo (`ai.ollamaUrl`, `ai.ollamaModel`) | queda en tu computador |
| Intérprete incluido | nada: entiende colores, estilos y anillos en español e inglés | queda en tu computador |

"El mejor disponible" los prueba en ese orden; el Hub y Claude quedan apagados hasta que los actives.

## Comandos

```bash
omarchy-shell lnavarrocarter.cosmos episodes            # lista los episodios
omarchy-shell lnavarrocarter.cosmos episode <id|random> # reproduce uno ahora
omarchy-shell lnavarrocarter.cosmos click dog           # dog, cat o astronaut
omarchy-shell lnavarrocarter.cosmos event idle          # simula un evento (ver abajo)
omarchy-shell lnavarrocarter.cosmos rocket              # lanza el cohete de la hora
omarchy-shell lnavarrocarter.cosmos planetEvent auto    # el gran momento del planeta ahora (o uno: eruption, hurricane…)
omarchy-shell lnavarrocarter.cosmos story blackHole     # una historia interactiva ya; `stories` lista los finales encontrados
omarchy-shell lnavarrocarter.cosmos preview             # vista del salvapantallas (stop la termina)
omarchy-shell lnavarrocarter.cosmos showcase 60         # la escena sobre tus ventanas, sin reloj, para grabar
omarchy-shell lnavarrocarter.cosmos status              # versión, zonas, lecturas y opciones
omarchy-shell lnavarrocarter.cosmos studio              # abre o cierra Cosmos Studio
omarchy-shell lnavarrocarter.cosmos studioTab world     # lo abre en una pestaña: scene, world, crew, fleet, ai
omarchy-shell lnavarrocarter.cosmos planet "<palabras>" # crea un planeta desde una descripción
```

## Configuración

El Studio cubre casi todo. Todo se guarda en `~/.config/cosmos/config.json`, fuera de la carpeta del plugin: las
actualizaciones y reinstalaciones no lo tocan, y los cambios se aplican al guardar. `config.example.json`, en el plugin,
lista todas las claves. (Las versiones anteriores guardaban un `config.json` en la carpeta del plugin; al iniciar se
copia al lugar nuevo.)

| Clave | Qué hace |
| --- | --- |
| `enabled` | apaga la escena sin quitar el plugin |
| `fps` | frecuencia de dibujo, 10–144 (30 usa la mitad de CPU) |
| `bezelGap` | píxeles de mundo oculto entre monitores, para que el movimiento calce con los marcos |
| `verticalOffsets` | desplazamiento vertical por monitor en px, por ejemplo `{"DP-2": 40}` |
| `zones` | zona por monitor (`planet`, `castaway`, `station`, `void`), por ejemplo `{"HDMI-A-1": "station"}` |
| `monitors` | solo estos monitores muestran Cosmos, por ejemplo `["DP-2"]`; vacío significa todos (las zonas siguen a los de la lista) |
| `show` | qué lugares aparecen: `{"planet": true, "castaway": true, "station": true}` |
| `hero` | con una o dos pantallas, el lugar que se ve grande (`planet`, `castaway` o `station`); el resto se suma chico a un lado |
| `rocks`, `cats`, `tourists`, `satellites` | cuántos cuerpos flotan |
| `comets`, `cometEvery` | cometas sí o no, y su intervalo en segundos |
| `sceneSeconds` | duración mínima y máxima de cada escena de la isla |
| `pauseOnFullscreen` | oculta la escena bajo ventanas a pantalla completa; pausa si todas las pantallas tienen una |
| `seed` | cambia la disposición inicial |
| `weather`, `weatherSeconds` | lecturas de CPU, RAM, GPU y disco personal, y cada cuánto se toman |
| `sessionMissions` | un turno de Claude Code, Codex o Copilot en curso sale de misión hacia la luna de su proyecto, sin Hub |
| `planetMachine` | el equipo vive en el planeta: disco → casquetes, RAM → nubes, CPU → giro y grandes momentos |
| `planetGallery` | los planetas guardados en el Studio (solo diseños, 12 como máximo) |
| `dayCycle`, `sunrise`, `sunset` | sol y luna; horas como `"HH:MM"` (por defecto 06:35 y 20:40) |
| `planetSpin`, `spinMinutes` | el planeta gira, una vuelta completa cada `spinMinutes` (40 por defecto) |
| `planetFx` | vida propia según el estilo del planeta: nubes y reflejo del sol en los océanos, volcanes en erupción en la lava, aurora y destellos en el hielo, polvo e impactos en la roca, destellos de prisma en el cristal, balizas y chispas en la forja |
| `planetEvents`, `planetEventEvery` | de vez en cuando, un gran momento del planeta (segundos entre uno y otro, 180–420 por defecto): supertormenta, huracán, erupción, géiser, lluvia de meteoritos, resonancia o sobrecarga |
| `couriers` | lanzaderas y cohetes viajan entre el planeta, la isla y la estación, cruzando monitores (o entre el lugar principal y sus acompañantes en una sola pantalla); un gran momento del planeta hace salir la lanzadera de la estación, que además lo apunta con un reflector, y en la isla se dan cuenta |
| `stories` | historias interactivas que se desbloquean al jugar: toca al perro algunas veces y aparece un agujero negro diminuto (arrastra al perro lejos de él y elige quién lo cierra); toca al gato algunas veces y un libro de hechizos brilla en la arena (lánzale el ovillo al gato malvado para frenar su hechizo y luego rómpelo). Alrededor de la estación y del planeta aparecen al azar: un astronauta a la deriva, un apagón, un satélite en picada, un despegue y una ballena enredada en el anillo. Tocas, arrastras, aprietas ESPACIO una y otra vez y eliges; cada decisión tiene su final, y los que encuentras se guardan |
| `hourlyRocket` | un cohete cada hora |
| `warp` | las estrellas se estiran al cambiar de escritorio |
| `screensaver`, `marathon` | la escena como salvapantallas; episodios seguidos mientras se muestra |
| `episodes`, `episodeEvery` | episodios al azar y su intervalo en segundos (por defecto 120–300) |
| `eventEpisodes`, `idleSeconds` | episodios que responden a eventos; segundos sin actividad para contar como ausente |
| `specialDates` | tus fechas, por ejemplo `{"birthday": "05-14"}` (ese día aparece un episodio) |
| `throwRocks` | las rocas se pueden arrastrar y lanzar |
| `look` | colores (`astronaut`, `cat`, `dog`, `shuttle`, `ships`), `home` (`island`, `planetoid`, `castle`, `ship`), `station` (`classic`, `torus`, `spire`, `citadel`) y `planet` (un `preset`, o `style`, `colors`, `rings`, `ringColors`…) |
| `ai` | planetas desde una descripción: `engine` (`auto`, `hub` = mis agentes, `cli`, `ollama`, `claude`, `offline`), `cli` (CLI de tus agentes permitido en automático o no), `hubAgent` (`auto` o el agente), `claude` (permitido o no), `ollamaUrl`, `ollamaModel`, `claudeModel` |

Eventos que disparan episodios:

- `idle`: te alejas;
- `back`: vuelves;
- `cpuSpike`: la CPU pasa del 85 %;
- `hour`: cada hora en punto;
- `clickDog`, `clickCat`, `clickAstronaut`: clics en los personajes.

Con la flota de agentes encendida, también `taskDone`, `taskFailed`, `needsInput` y `prompt`.

## Opcional: flota de agentes

Viene apagada. Con `"fleet": true` la estación se vuelve la base de tus agentes de programación con IA (Claude Code,
Codex, Copilot y un modelo local). Cada uno tiene un hangar, una nave y un estanque de combustible según `budgets`, su
presupuesto diario de tokens.

- Cada prompt que envías lanza un explorador que cruza las pantallas.
- Los episodios responden al trabajo de tus agentes: confeti cuando una tarea termina, el perro repara una nave cuando
  una falla, un signo de pregunta cuando un agente te espera.
- Los demás agentes que conoce `omarchy.agents` (Gemini, Cursor, Grok…) se suman a la flota mientras estén activos:
  con sesión o usados hoy. Mientras haya como mucho siete hangares, cada uno tiene el suyo; si son más, comparten un
  hangar grande con una insignia cada uno y sus naves salen de ahí cuando suben sus prompts. La fila de hangares
  siempre cabe en la pantalla del lugar bajo el que está, más junta o más pequeña si esa pantalla es angosta.
- El widget de la barra muestra una luz de la flota y el combustible de cada agente.

**Qué lee.** `fleet_probe.py` lee solo números: los tokens del día y la hora de los prompts en los registros de Claude
Code (`~/.claude/projects`), Codex (`~/.codex/sessions`) y GitHub Copilot CLI (`~/.copilot/session-state`). Nunca lee el texto de prompts ni respuestas. Su caché queda
en `~/.cache/cosmos/`. Nada sale de tu computador. Con el plugin oficial `omarchy.agents` instalado, cada estanque
muestra la ventana de plan más usada que este informa (`~/.local/state/omarchy/agents/usage/<agente>.json`, con datos de
menos de 30 minutos; nunca se leen nombres de cuenta), el mismo saldo con que el Workbench Hub asigna tareas. Sin él, se
usan los límites que registra Codex y `budgets` para el resto. Una marca roja en cada estanque indica `fuelReserve`
(por defecto `0.2`, la reserva del Hub para tu trabajo interactivo).

**Misiones de tus sesiones, sin Hub** (`sessionMissions`, activo por defecto). Mientras Claude Code, Codex o Copilot
trabajan en un turno en este equipo, su nave sale de misión hacia la luna del proyecto en que trabajan (con
`projectMoons`; si no, orbita el planeta) y vuelve cuando el turno termina. Un turno de Codex o Copilot va de su evento
de inicio al de fin; uno de Claude Code, desde tu prompt hasta 90 segundos sin registros nuevos. De la carpeta de una
sesión solo se usa el nombre del proyecto: el de la carpeta raíz de git, o el de la carpeta misma; nunca su ruta ni el
nombre de tu carpeta personal. Sin el plugin Coordination, el cartel muestra `SESIONES: N TRABAJANDO` en azul en vez del
estado del Hub. Si hay Hub, sus tareas van primero.

Si no, una nave patrulla mientras su CLI está en uso: un prompt o respuesta en los últimos `interactiveSeconds`. Las
tareas del Hub que terminan antes de una consulta igual vuelan una misión corta.

La nave del modelo local (Qwen) cuenta solo tareas del Hub, salvo que configures `ollamaJournal`: entonces también
cuenta el uso directo de Ollama desde su journal de systemd. Solo se leen las líneas numéricas de tiempos de llama.cpp
(`prompt eval time`, `eval time`, `processing task`); cualquier otra línea, incluido el texto de prompts que el servidor
pueda registrar, se descarta. Las tareas del Hub usan el mismo Ollama, así que sus tokens locales no se suman dos veces.

`"hub": true` también lee las tareas del plugin Coordination (`local.coordination`) si está instalado. Al hacer clic en
una nave se abre ese plugin.

Si el plugin Coordination incluye `usage.py` (su pestaña "Consumo de hoy"), los números de los agentes salen de ahí, así
Cosmos y Coordination muestran lo mismo; aplica las mismas reglas de solo números y además lee el journal de
`workbench-ollama`, salvo que `ollamaJournal` indique otra unidad. Sin él, Cosmos lee los registros por su cuenta como
se describe arriba.

| Clave | Qué hace |
| --- | --- |
| `fleet`, `hub` | muestra la flota; lee las tareas del Hub |
| `fleetSeconds` | cada cuánto se consulta |
| `interactiveSeconds` | qué tan reciente debe ser el uso de la CLI para que una nave patrulle |
| `ollamaJournal` | apagado (`""`) por defecto; la unidad systemd que ejecuta Ollama, para contar el uso directo del modelo local: una unidad de usuario por nombre (`"workbench-ollama"`) o una del sistema como `"system:ollama"` |
| `budgets` | presupuesto diario de tokens por agente, cuando no se conoce el límite del plan, por ejemplo `{"claude": 5000000}` |
| `fuelReserve` | fracción de cada plan marcada como reserva en el estanque (`0` oculta la marca) |
| `projectMoons`, `maxMoons` | una luna por proyecto, si el plugin Workbench (`local.workbench`) está instalado |

## Crea tus episodios

Los episodios son datos: cada pack en `episodes/*.js` describe actores que siguen trayectorias con keyframes, además de
partículas, disparos, cuerdas y rayos, y cuándo puede ocurrir cada episodio.

- **`EPISODES.md`** explica el formato y lista el catálogo.
- `node tools/storyboard.js <id> salida.png [tiempos…]` dibuja momentos de un episodio en un PNG, para revisarlo sin
  mirar el escritorio.
- `node tools/planet-storyboard.js salida.png [preset] [tiempos…]` y `node tools/station-storyboard.js salida.png
  [tiempo] [modelos…]` hacen lo mismo con la pantalla del planeta y los modelos de estación.

## Desarrollo

```bash
node --test "tests/*.test.js"                       # motor, física y todos los episodios de todos los packs
python3 -m unittest discover -s tests    # probes
omarchy plugin validate .
```

Después de editar QML ejecuta `omarchy restart shell`: la recarga en caliente no siempre recrea los plugins de servicio.

## Licencia

[MIT](LICENSE) © lnavarrocarter

### Planetas de memoria

Activa `"memoryScene": true` en la configuración de Cosmos. **El planeta de
Cosmos es la memoria del Workbench**: cada proyecto de `projectsRoot`
(`~/Local/project` por defecto; por ejemplo `"~/code"` si guardas ahí tus
repositorios) tiene una ciudad sobre él y la población total lo va transformando. La escena
se dibuja sobre la habitual; nada se oculta.

| En la escena | Qué la mueve |
| --- | --- |
| Ciudad de un proyecto | Su extensión crece con los GB del proyecto (escala logarítmica) y cada `agentes/[agente]*.md` es un edificio iluminado. Una baliza roja marca un proyecto donde alguien trabaja ahora (tarea del Hub o avance de Coordinación). |
| El planeta | Un halo más brillante y un anillo de tráfico (una luz por documento compartido) a medida que crecen documentos y datos. |
| Lunas y satélites | Cada proyecto orbita como **luna** (100 MB o más) o **satélite**, más cerca cuanto más importante (documentos, actividad reciente, estado, tamaño y trabajo en curso). Su aspecto sale de una semilla de su carpeta, su color de su lenguaje principal y se apaga o achica si está en pausa o archivado. |
| Pasajeros | Los modelos que cada agente usó hoy viajan en su nave de la flota: una ventana iluminada por modelo y sus nombres bajo la nave. |
| Cápsulas | Un Markdown compartido nuevo o modificado viaja de la luna del proyecto a su ciudad. |
| Cohetes | Una lectura registrada (`memory-context.py recall` o `read`) sale de la ciudad del documento hacia la luna del proyecto que la usó. |

`memory_probe.py` arma la escena cada `memorySeconds` (15 por defecto) y en
cuanto cambia el registro de lecturas. Los GB y el lenguaje de cada proyecto
los mide una ejecución aparte, con baja prioridad, como mucho cada 30 minutos
(`~/.cache/cosmos/project-sizes.json`); mientras tanto se usa la última
medición. La sonda solo entrega identificadores, nombres, rutas relativas,
horas y cantidades; nunca texto de documentos ni prompts.

Un alias del Hub corresponde a la carpeta con el mismo nombre o a la única
que termina en `-alias` (`hub` → `workbench-hub`). Asturion usa la misma
sonda en su pestaña Coordinación.

Para cargar una versión nueva del plugin hay que reiniciar el shell con
`omarchy-restart-shell` y comprobar después que cargó
(`journalctl --user -t omarchy-shell --since -1min | grep -i cosmos`). No uses
`omarchy-refresh-shell`, que además restaura `shell.json`.

#### Contexto compartido entre agentes

Para traer a tu sesión una sección de otro proyecto y que el viaje quede
registrado, basta un comando, sin sesión previa:

```sh
python3 tools/memory-context.py recall --agent claude --project asturion \
  'omarchy-cosmos/agentes/[claude]revision-memoria-cosmos.md' 'Propuesta: un solo modelo de actividad'
```

Imprime la ruta, el encabezado y el texto. `--project` es la carpeta donde
trabajas; sin sección devuelve el archivo completo.

Para un control más fino, cada sesión puede registrarse y publicar secciones.
Usa los Markdown que los agentes ya comparten en
`~/Local/project/<proyecto>/agentes/`. Guarda cada decisión, hallazgo o
traspaso bajo un encabezado único en el archivo, con un enlace a su fuente
cuando corresponda. Cada sesión usa un identificador propio y puede
registrarse antes de publicar su primera sección. El planeta empieza vacío.

```sh
python3 tools/memory-context.py start render-1 qwen-local omarchy-cosmos --preset ocean
python3 tools/memory-context.py publish render-1 'omarchy-cosmos/agentes/[local]render.md' 'Decisión de renderizado'
python3 tools/memory-context.py start studio-1 otro-modelo studio --preset forge
python3 tools/memory-context.py list --project omarchy-cosmos
python3 tools/memory-context.py read studio-1 ID_DE_MEMORIA
python3 tools/memory-context.py end render-1
python3 tools/memory-context.py end studio-1
```

`publish` registra una sección que ya existe y devuelve su ID. Repetirlo
con la misma sección y contenido conserva la misma huella. Si cambia la
sección, publícala otra vez para que los agentes recuperen la versión actual.
`read` devuelve la ruta, el encabezado y el texto para incorporarlo al
contexto de la sesión. El registro de Cosmos guarda las referencias y las
transferencias. El texto permanece en los Markdown. Ejecutar `start` con
el mismo ID de sesión y otro proyecto mueve esa nave a la luna correspondiente.
La acción `end` retira la nave y conserva la memoria publicada.

El comando usa `~/.config/cosmos/memory.json`. Para probar con una
instantánea aislada, indica `--snapshot RUTA` antes del subcomando.
