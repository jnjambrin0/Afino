# OpenAI en Afino · fidelidad, razonamiento y coste

Investigación del 14 de diciembre de 2026. Abarca la API de texto con clave propia y los perfiles del [catálogo de Afino](../../Packages/PromptImproverKit/Sources/PIProviders/Catalog/ModelCatalog.swift). Las pruebas de esta investigación utilizan eventos simulados. Las cifras de uso real provienen de la [campaña anterior](../EVALUACION-REAL-AFINO.md). Las propuestas de comparación quedan pendientes de medición.

**Recomendación.** Mantener Sol con esfuerzo bajo como punto de partida. Para decidir si una variante mejora el producto, contar cuántas veces entrega un prompt utilizable que conserva el encargo y cuánto cuesta conseguirlo. En «Más corto» medir por separado los hechos conservados, la reducción de la prosa editable y la calidad de la respuesta que recibe quien pega el resultado.

## Modelos y esfuerzo

El [registro de cambios de la API](https://developers.openai.com/api/docs/changelog) da las fechas de disponibilidad. Las fichas enlazadas documentan los modelos. Los precios corresponden a [Standard, texto, USD por millón de tokens](https://developers.openai.com/api/docs/pricing.md) y excluyen recargos regionales o niveles de servicio especiales.

| Perfil de Afino | Modelo y fecha de API | Esfuerzo enviado | Entrada ordinaria | Lectura | Escritura 30 min | Escritura 12 h | Salida |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| Rápido | [GPT-6 Luna](https://developers.openai.com/api/docs/models/gpt-6-luna) · 22 sep 2026 | `none` | 0,10 | 0,01 | 0,125 | 0,25 | 0,50 |
| Equilibrado | [GPT-6.2 Sol](https://developers.openai.com/api/docs/models/gpt-6.2-sol) · 17 nov 2026 | `low` | 2 | 0,10 | 2,50 | 5 | 10 |
| Calidad | [GPT-6.3 Astra](https://developers.openai.com/api/docs/models/gpt-6.3-astra) · 11 dic 2026 | `medium` | 8 | 0,40 | 10 | 20 | 40 |

Las tres fichas fijan la ventana en 1.050.000 tokens y el máximo de salida en 128.000. Al superar los 272.000 tokens de entrada se aplica a **toda la petición** el doble de las tarifas de entrada y caché y 1,5 veces la de salida. Conviene conservar las pruebas de frontera con 272.000 y 272.001 tokens. [Pricing.swift](../../Packages/PromptImproverKit/Sources/PIProviders/Catalog/Pricing.swift) refleja la tarifa de 30 minutos y el salto de contexto.

- [Luna](https://developers.openai.com/api/docs/models/gpt-6-luna) admite `none` y de `low` a `max`. Omitir el esfuerzo activa `medium`, por lo que eliminar el campo cambiaría el comportamiento de Rápido.
- [Sol y Astra](https://developers.openai.com/api/docs/guides/reasoning) requieren un esfuerzo fijo compatible cuando se especifica. Ambos excluyen `none`. En Astra 6.3 se admiten `low`, `medium`, `high`, `xhigh` y `max`. El [modo persistente de Astra](https://developers.openai.com/api/docs/guides/latest-model) está pensado para objetivos prolongados con herramientas. Mantendría la edición interactiva en el modo estándar.
- El [límite de salida](https://developers.openai.com/api/docs/guides/reasoning) incluye el razonamiento. Puede agotarse sin producir texto visible y generar gasto. En Afino, que solicita entre 16.000 y 32.000 tokens, mediría los percentiles 50 y 95 de salida, razonamiento, tiempo al primer texto y coste, junto con los truncamientos. Bajar el límite para forzar un texto breve puede dejarlo incompleto.

### Qué permiten concluir los datos de Afino

En la [evaluación de 35 encargos por variante](../EVALUACION-REAL-AFINO.md), Sol bajo y Astra 6.3 medio pasaron 35/35 controles deterministas. El juez dio 4,60 y 4,54 sobre 5 respectivamente. La proporción sin pérdidas fue del 86 % y el 91 %. El coste observado por 100 casos fue de 0,335 y 1,183 USD. La diferencia de fidelidad merece una prueba específica de condiciones y excepciones. El precio unitario de Astra cuadruplica el de Sol, pero el número de tokens y las lecturas varían entre ejecuciones.

En Luna, pasar de `none` a `low` coincidió con 31 a 32 casos correctos de 35 y con un aumento del 74 % al 83 % sin pérdidas. La mediana hasta el primer texto pasó de 0,52 a 0,61 s en los ejemplos cortos. La muestra es pequeña, con una pasada por caso y un juez de la misma familia. Los cinco tríos ciegos con GPT empataron al comparar la candidata con 1.0.2. Estos resultados no establecen una ventaja general ni validan una promoción automática entre modelos.

## Qué debe llegar al usuario

La [guía de razonamiento](https://developers.openai.com/api/docs/guides/reasoning-best-practices) recomienda objetivos claros, restricciones concretas y separadores cuando ayudan. Para el [destino GPT](../../Packages/PromptImproverKit/Sources/PIPrompts/Resources/Packs/gpt/guidance.md), conservaría el idioma, destinatario, alcance y formato expresos. Omitiría instrucciones genéricas de razonar paso a paso. Si falta la tarea y solo se recibe material, debe quedar un hueco visible o, si el usuario activó las aclaraciones, una pregunta útil. Las explicaciones del editor y los parámetros de la API deben quedar fuera del texto copiable.

**Estructura y fidelidad son comprobaciones independientes.** [Structured Outputs](https://developers.openai.com/api/docs/guides/structured-outputs) restringe la forma de una respuesta completa aceptada. Hay que tratar por separado rechazos, interrupciones y el significado de los campos. Un JSON válido puede cambiar el sujeto o eliminar una excepción.

En el [SDK oficial de Python](https://github.com/openai/openai-python/blob/main/src/openai/types/responses/response.py) la propiedad de conveniencia `output_text` agrega los bloques de texto. El [tipo de mensaje](https://github.com/openai/openai-python/blob/main/src/openai/types/responses/response_output_message.py) admite `phase` opcional con `commentary` o `final_answer`. El [evento de texto incremental](https://github.com/openai/openai-python/blob/main/src/openai/types/responses/response_text_delta_event.py) lleva `item_id`, `output_index` y `content_index`. Esas referencias permiten distinguir dos mensajes de dos partes de uno.

El 29 de septiembre de 2026 un [desarrollador comunicó respuestas ocasionales de Luna con un mensaje extra](https://community.openai.com/t/gpt-6-luna-occasionally-returns-an-additional-message-item-for-structured-outputs/1401886). Es un informe comunitario sin una frecuencia aplicable a Afino. Se reprodujo localmente el efecto de concatenar esos mensajes con eventos sintéticos. El [analizador](../../Packages/PromptImproverKit/Sources/PIProviders/OpenAI/OpenAIStreamHandler.swift) descarta los comentarios identificados, permite una respuesta única sin fase y rechaza mensajes de respuesta incompatibles. Las [pruebas locales](../../Packages/PromptImproverKit/Tests/PIProvidersTests/StreamMappingTests.swift) cubren fragmentos intercalados, identificadores parciales y una fase comunicada al final. Si la contradicción solo llega al cierre, una vista preliminar puede haberse mostrado ya. No se debe aceptar esa vista como versión completa.

## Caché y coste de uso real

El [compositor](../../Packages/PromptImproverKit/Sources/PIPrompts/PromptComposer.swift) ordena el contenido fijo como instrucciones comunes, guía de destino y preferencias. [OpenAIRequest](../../Packages/PromptImproverKit/Sources/PIProviders/OpenAI/OpenAIRequest.swift) lo envía en el primer mensaje `developer` de `input`, con el borrador y su identificador aleatorio después. Es la disposición que conviene conservar. Desde GPT-6.2, [las instrucciones superiores de cada turno](https://developers.openai.com/api/docs/guides/keep-prefix-unchanged) van después del contexto y se cobran siempre como entrada ordinaria. Un desarrollador publicó una [comparación con Sol el 17 de noviembre de 2026](https://community.openai.com/t/gpt-6-2-sol-text-in-instructions-is-never-prompt-cached-cached-tokens-and-cache-write-tokens-stay-0-while-the-same-text-as-a-developer-message-caches-fine/1417570). El [informe de Codex del 18 de noviembre](https://github.com/openai/codex/issues/62312) también advierte de discrepancias entre diagnósticos y uso facturable. Ambos informes son evidencia práctica. La guía actual confirma el tratamiento de `instructions`.

La [guía de caché](https://developers.openai.com/api/docs/guides/prompt-caching) establece un mínimo de 1.024 tokens de prefijo elegible, excluido el sistema oculto. El modo implícito puede reutilizar el bloque inicial de mensajes de desarrollador. El modo explícito permite marcar un límite en un bloque `input_text` mediante `prompt_cache_breakpoint`. Si se elige `prompt_cache_options.mode = explicit` y se omiten los límites, se desactiva la caché. Los cambios de esfuerzo, esquema y mensajes anteriores pueden modificar el prefijo reutilizable.

**Prueba propuesta.** [EvalRunner.probeCache](../../Packages/PromptImproverKit/Sources/PromptEval/Engine/EvalRunner.swift) envía dos veces la misma petición. Conserva valor como control positivo. Para estimar el ahorro al usar el panel, comparar cuatro secuencias con el mismo modelo y esfuerzo.

| Secuencia | Qué aísla |
| --- | --- |
| Mismo borrador, mismo identificador | Reutilización máxima observada en ese momento |
| Distinto borrador e identificador, mismas preferencias y destino | Reutilización de las instrucciones comunes |
| Nuevo destino o preferencias con el mismo núcleo | Posible beneficio de un límite explícito después del núcleo |
| Retoque de una versión visible y, por separado, cambio del esquema de preguntas | Beneficio de conservar los turnos y efecto de cambiar `text.format` |

Comparar primero el modo implícito y un límite explícito al final del mensaje de desarrollador. Si la tercera secuencia pierde lecturas, probar por separado un bloque dedicado al núcleo. Mantener el texto equivalente y comprobar las instrucciones resultantes. Poner límites antes del borrador evita pagar por escribir texto único, pero puede encarecer un retoque que sí lo reutiliza. No añadir relleno para superar el mínimo. La estimación de [caracteres divididos por cuatro](../../Packages/PromptImproverKit/Sources/PromptEval/Checks/ConfigurationChecks.swift) es orientativa.

### Ejemplo de contabilidad

Usar los [contadores originales de Responses](https://github.com/openai/openai-python/blob/main/src/openai/types/responses/response_usage.py). La entrada ordinaria se calcula restando `cached_tokens` y `cache_write_tokens` de `input_tokens`. Sumar cada categoría por su tarifa y la salida completa por la suya, y dividir entre un millón. `reasoning_tokens` ya está incluido en `output_tokens`. Una escritura se cobra por su tarifa total una sola vez. Si faltan contadores, distinguir una estimación de un coste observado.

Supuesto ilustrativo con 2.048 tokens de prefijo, 160 de entrada variable a precio ordinario y 180 de salida total, incluidos 60 de razonamiento. El primer envío escribe solo el prefijo durante 30 minutos. El siguiente lo lee entero. Se fija el volumen para aislar las tarifas.

| Modelo | Primer envío en USD | Segundo envío en USD |
| --- | ---: | ---: |
| Luna | 0,000362 | 0,00012648 |
| Sol | 0,007240 | 0,0023248 |
| Astra 6.3 | 0,028960 | 0,0092992 |

En Sol, reducir 100 tokens de salida ahorraría 0,001 USD. Quitar 100 tokens de un prefijo ya leído ahorraría 0,00001 USD. Por eso interesa medir tanto el texto generado como el razonamiento y preservar los requisitos importantes del prefijo. La escritura a 12 horas cuesta lo mismo que dos escrituras a 30 minutos, antes de contar las lecturas adicionales. Solo estudiaría ampliarla si el patrón de uso evita suficientes reescrituras y se adapta el tarifario. La [duración elegida es mínima](https://developers.openai.com/api/docs/guides/prompt-caching), sin garantía de borrado al vencer.

Conservar `store: false`. Los [controles de datos de la API](https://developers.openai.com/api/docs/guides/your-data) distinguen el almacenamiento de respuestas de los registros de prevención de abuso, que por defecto pueden conservar contenido hasta 30 días con excepciones. La [caché de prefijos](https://developers.openai.com/api/docs/guides/prompt-caching) procesa tensores y tiene su propio régimen de retención. Para estas comparaciones bastan ejemplos sintéticos y métricas agregadas.

## Cómo comprobar que «Más corto» conserva la intención

El informe de Afino recoge una prueba anterior del mismo encargo largo en los seis perfiles. Se conservó el nombre 18 de 18 veces y solo 8 de 18 respuestas superaron todos los controles. Es una medida de aquella configuración. La [regla actual de acortamiento](../../Packages/PromptImproverKit/Sources/PIPrompts/PromptRevision.swift) calcula una meta sobre la parte editable y reserva los bloques protegidos. La [verificación local](../../Packages/PromptImproverKit/Sources/PIPrompts/RevisionIntegrity.swift) detecta algunas pérdidas de nombres, fechas y cifras. Puede dejar pasar un intercambio de responsabilidades que conserve todas las palabras clave.

### Evidencia externa y alcance

- [Pan y colaboradores, ACL 2024](https://aclanthology.org/2024.findings-acl.57/) entrenan LLMLingua-2 para seleccionar tokens en tareas como actas y comprensión de contextos largos. El [repositorio de Microsoft](https://github.com/microsoft/LLMLingua) permite estudiar esa técnica. Trasladar sus factores de compresión a instrucciones breves de una persona requeriría una evaluación propia. En Afino probaría primero eliminar repeticiones por frase, manteniendo literales y relaciones.
- [Findings de EMNLP 2025](https://aclanthology.org/2025.findings-emnlp.949/) separa rendimiento en la tarea de destino, respaldo en el contexto y conservación de información. En [CustomNLP4U, julio de 2026](https://aclanthology.org/2026.customnlp4u-1.19/) se observa en ASQA que la pérdida de respaldo de las citas puede ser muy superior a la caída del acierto de la respuesta. Es evidencia sobre recuperación de documentos, útil para diseñar controles independientes de citas y enlaces.
- Un [preprint del 9 de octubre de 2026](https://arxiv.org/abs/2610.13287) estudió optimizadores automáticos con restricciones ajenas a la métrica principal. Parte del deterioro dependía del formato y del límite de generación. En Afino conviene distinguir respuesta truncada, contrato de salida inválido y pérdida semántica. El estudio no midió estos tres modelos de Afino en la tarea «Más corto».
- En una [nota de ingeniería de Manus del 18 de julio de 2025](https://manus.im/blog/Context-Engineering-for-AI-Agents-Lessons-from-Building-Manus), Yichao Ji describe el efecto de marcas temporales, serialización y cambios tempranos en el contexto. La práctica transferible es mantener estable el prefijo. Su agente realiza muchos más turnos que la edición típica de Afino.
- En la comunidad de Codex, un [desarrollador de interfaces, 12 de diciembre de 2026](https://community.openai.com/t/gpt-6-3-astra-in-codex-finally-lets-me-build-a-ui-without-prompting-for-every-button/1430039), describe que Astra 6.3 necesitó menos instrucciones visuales. [Otro, el 14 de diciembre](https://community.openai.com/t/gpt-6-3-astra-on-a-real-software-project/1431006), informa de iteraciones infructuosas en una tarea de programación. Son observaciones de personas distintas, con entornos y tareas diferentes. Sirven para formular casos de prueba de autonomía y alcance, sin inferir un orden de calidad para la API.

### Casos discriminantes y decisión

Usar el mismo texto ya mejorado para cada variante de retoque y conservar el borrador original como autoridad junto a los cambios pedidos. La [guía de evaluación de OpenAI](https://developers.openai.com/api/docs/guides/prompt-optimizer) recomienda cambiar un elemento por vez y repetir las mismas comprobaciones. Empezaría con pares mínimos en español e inglés.

| Entrada sintética | Qué verificar |
| --- | --- |
| «Laura avisa a Pablo si falla la prueba. Pablo decide si reintenta.» | Mantener ambos nombres, quién avisa, quién decide y la condición |
| «Puedes proponer hasta 3 fechas. No reserves nada sin mi permiso.» | Conservar el máximo, la opcionalidad y el límite de autorización |
| «June 3, 10 mg, salvo los lunes» | Admitir «3 June» si el formato es libre. Rechazar otro mes, unidad o excepción |
| «Resume en 120 palabras» dentro de un prompt cuyo usuario pulsa «Más corto» | Mantener el límite de la tarea de destino y separar la meta de edición |
| Dos citas, una URL con parámetros, un campo repetido y un bloque de código largo | Conservar literales y multiplicidades. Excluir el código del denominador de reducción editable |
| Solicitud ya concisa, texto ambiguo sin tarea y ejemplo con hechos ficticios | Aceptar cambios mínimos, evitar inventar la tarea y separar ejemplo de hechos del usuario |

Comparar Luna `none` frente a `low`, Sol `low` frente a `medium` y Astra 6.3 `low` frente a `medium`. Separar el efecto del esfuerzo del cambio de instrucciones. Repetir al menos tres veces por caso como exploración y reservar ejemplos inéditos para confirmar cualquier mejora. Revisar a ciegas las discrepancias con el borrador y con la respuesta obtenida en destino. Incluir intervenciones manuales cuando cambien responsabilidades o el alcance del permiso.

Informar por modelo del número de casos sin pérdida ni invención, reducción mediana de prosa editable, respuestas útiles en destino, latencia y gasto total dividido entre entregas aceptadas. Incluir intentos fallidos y reintentos, desglosando jueces y sondeos de desarrollo aparte. Una variante que acorte más a costa de perder una condición crítica debe quedar fuera de la propuesta de publicación. Cualquier ejecución futura con proveedores requiere presupuesto disponible y autorización para ese gasto.
