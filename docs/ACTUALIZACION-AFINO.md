# Afino · actualización integral

14 de diciembre de 2026 · Rama de desarrollo `codex/afino-actualizacion-integral` · Base `v1.0.2` (`be37b3f`)

La versión 1.1.0 reúne estos cambios. Se autorizó la distribución con las limitaciones de fidelidad documentadas. La [evaluación de prepublicación](AFINO-PREPUBLICACION.md) recoge los tres pases de la matriz completa, el cambio de motor y los límites que quedan por verificar. La [primera evaluación](EVALUACION-REAL-AFINO.md) conserva los resultados históricos.

## Qué cambia al usarla

- **Logos.** El panel muestra el motor activo a la izquierda de la flecha y el destino a la derecha. Los SVG se incluyen en la aplicación. Al pasar el puntero por el motor se muestra su nombre.

- **Más corto** ajusta el objetivo al texto que se puede editar. En ⌘K, «Comparar cambios» muestra la versión base, el resultado y la variación de palabras. Si faltan indicios importantes, Afino frena la copia automática y señala posibles pérdidas en la versión anterior.

- **Flujo habitual.** La primera mejora sigue siendo directa. Las guías ajustan cuánto intervenir según la precisión del encargo, mantienen las restricciones y distinguen revisar, planificar y editar. El historial conserva versiones, incluida la relación entre retoques y adaptaciones. Si cambias de destino y pulsas Retorno, Afino usa la versión que estás viendo.
- **Preguntas.** Ajustes › General permite activarlas. Están desactivadas de inicio. En un modelo compatible se muestran hasta tres preguntas juntas si falta algo esencial. Omitirlas conserva la base sin otra llamada. Al responder, incluso parcialmente, se hace un solo retoque. El texto resultante puede incluir los datos contestados. El formulario no se guarda.
- **Destinos.** Claude, ChatGPT, Gemini y Cualquier modelo conservan sus posiciones. Codex, Claude Code, Perplexity y Grok se pueden habilitar uno a uno. Solo recibe el texto el proveedor elegido para mejorar el prompt. Los destinos no abren cuentas, ejecutan comandos ni realizan búsquedas.
- **Precios.** El flujo de escritura queda libre de importes. Consulta ⌘K › Ver coste sobre un resultado, Ajustes › Motor › Ver tarifas para comparar proveedores o Ajustes › Consumo para ver totales. Son estimaciones en USD. Un importe desconocido se señala como pendiente. La factura depende de los precios y condiciones de cada cuenta.
- **Privacidad.** El registro local de consumo empieza activo y se puede pausar o borrar con independencia del historial. Los acumulados diarios se guardan por proveedor y modelo. Los últimos 500 intentos como máximo conservan el desglose asociado a la mejora, sin claves, borradores ni respuestas. No se estima el coste de prompts antiguos a partir del texto.
- **Uso diario.** Si copias algo mientras llega un resultado, Afino respeta la última copia y deja disponible la acción manual. Al mejorar un borrador o adaptarlo, avisa si falta o cambia un bloque de código delimitado por acentos graves, una variable con llaves dobles o una etiqueta de las plantillas compatibles. Los retoques explícitos sí pueden modificarlo. Desactivar el historial descarta la lista y la memoria de navegación. Una clave puede estar guardada y pendiente de verificación. Un fallo tardío de una clave anterior no invalida su sustituta.

## Modelos y fuentes

El catálogo incluido reúne nueve modelos con sus tarifas estándar, tramos de entrada y precios de caché. Los identificadores adicionales que devuelva la cuenta pueden carecer de tarifa. La configuración manual evita parámetros de esfuerzo desconocidos. La aplicación conserva su propio límite de salida aunque el modelo acepte más.

| Perfil | Anthropic | OpenAI | Evidencia nueva de calidad |
| --- | --- | --- | --- |
| Rápido | Haiku 5.5, bajo, razonamiento desactivado si se admite | GPT-6 Luna, sin esfuerzo | Se concentraron los fallos de conservación de texto |
| Equilibrado | Sonnet 5.5, bajo | GPT-6.2 Sol, bajo | Comparación con las guías de 1.0.2 |
| Calidad | Opus 5.5, medio | GPT-6.3 Astra, medio | Sustituye a GPT-6.2 Astra en el perfil |

Se pueden seleccionar también GPT-6.1 Terra, GPT-6.2 Astra y Fable 5.2 si están disponibles. El comparador contempla 18 configuraciones. Las tarifas se contrastaron con [OpenAI](https://developers.openai.com/api/docs/pricing) y [Anthropic](https://platform.claude.com/docs/en/about-claude/pricing). Las guías y su fecha constan en los [ocho paquetes locales](../Packages/PromptImproverKit/Sources/PIPrompts/Resources/Packs), incluidos [OpenAI](https://developers.openai.com/api/docs/guides/prompt-engineering), [Claude](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices), [Gemini](https://aistudio.google.com/docs/prompting-strategies), [Codex](https://learn.chatgpt.com/guides/best-practices), [Claude Code](https://code.claude.com/docs/en/best-practices), [Perplexity](https://docs.perplexity.ai/docs/agent-api/prompt-guide) y [Grok](https://docs.grok.com/developers/tools/web-search).

## Verificación inicial del piloto

| Comprobación | Resultado local |
| --- | --- |
| Pruebas Swift sin credenciales | 830 superadas en siete módulos de pruebas |
| Compilación de desarrollo | Debug y optimizada mediante `scripts/build.sh` y `scripts/build.sh Release`, ambas con identificador de desarrollo |
| Panel AppKit y motor de demostración | Reintento, fallo sin conexión, recuperación, mejora, retoque, adaptación a Codex, selección, copia simulada, reapertura con destino oculto, desactivación del historial, preguntas agrupadas, omisión y apertura del coste |
| Preguntas y consumo | Respuesta parcial, JSON dañado, omisión y coste simulado de 0,008 + 0,003 + 0,004 = 0,015 USD. Se probaron 55 mejoras el primer día, cambio de mes y de tarifa, recarga, pausa y borrado |
| Catálogo | Exportación y empaquetado con clave temporal, verificación de Ed25519, rechazo de firma alterada, esquema incompatible o versión antigua y recuperación local |
| Presupuesto común | Dos reservas de 0,20 USD en competencia con 0,30 USD de saldo permiten una sola. El límite persiste entre instancias y se bloquea el envío al agotarse o faltar la tarifa |
| Comparación de respuestas | Ensayo sin red y respuestas reales con datos sintéticos. Puntuación a ciegas de los textos y cálculo de empates, victorias y derrotas |
| Interfaz | Capturas de Ajustes en español e inglés, claro y oscuro. Revisión visual parcial, con datos ficticios |

Los comandos reproducibles figuran en [CONTRIBUTING](../CONTRIBUTING.md). Las evidencias locales se generan en `build/afino-qa/` y quedan fuera de Git. La aplicación Debug usa el identificador de desarrollo. No se sustituyó la instalada.

## Qué dicen los datos anteriores

Se emparejaron 16 resultados de dos ejecuciones históricas y se volvió a comprobar la última muestra disponible (`smoke-3`) sin hacer peticiones. Cada proveedor tenía dos ejemplos de cada uno de los cuatro destinos originales. Las notas son las del juez guardado. La prueba automática detectó, entre otras cosas, la pérdida de «Ilse». El informe histórico sigue fallando los requisitos de fidelidad.

| Equilibrado histórico | Casos | Controles correctos | Nota sobre 5 | Sin invenciones | Sin omisiones | Mediana de primer texto / total |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Sonnet 5.5 | 8 | 7 | 4,12 | 75 % | 87,5 % | 0,80 / 2,41 s |
| GPT-6.2 Sol | 8 | 8 | 4,25 | 87,5 % | 100 % | 0,81 / 1,52 s |

Estos resultados pertenecen al material anterior. No permiten atribuir ganancias a la candidata ni conocer cómo usan la aplicación personas reales. Se analizaron los flujos de código y pruebas sin leer historiales personales.

## Pendiente antes de publicar

1. **Calidad.** La [matriz ampliada](AFINO-PREPUBLICACION.md) ya contiene tres repeticiones por combinación. Queda corregir los fallos de fidelidad y repetir los [criterios de evaluación](EVALUATION.md) sobre la candidata definitiva. El límite es acumulado entre ensayos.
2. **Uso y accesibilidad.** Probar las herramientas de destino por separado. Quedan la actualización desde una copia instalada de 1.0.2 en un entorno aislado, el atajo global entre aplicaciones y una pasada manual completa con foco y VoiceOver. Las pruebas de migración se hicieron con datos sintéticos.
3. **Distribución.** Revisar semanalmente las fuentes y publicar el catálogo firmado por el canal descrito en [mantenimiento](RELEASING.md#model-and-price-catalog). La descarga pública y la actualización de una copia distribuida siguen pendientes. Hasta entonces se usa el catálogo incluido o el último válido. Las guías y los perfiles se entregan con versiones de Afino. La evaluación previa se hizo con firma de desarrollo.
