# Afino · evaluación de prepublicación

14 de diciembre de 2026 · [Alcance](ACTUALIZACION-AFINO.md) · [Piloto](EVALUACION-REAL-AFINO.md) · [Reproducción](EVALUATION.md)

**Resultado de la evaluación y decisión de entrega**

La evaluación automática conjunta no superó los umbrales de publicación. Para 1.1.0 se aprobó distribuir la actualización integral con esta limitación conocida. Se mantienen los criterios y las puntuaciones originales. Hay que revisar las restricciones importantes al abreviar, especialmente en Rápido.

Calidad de OpenAI ya usa GPT-6.3 Astra con esfuerzo medio y superó todos los criterios de la matriz. Los demás perfiles presentaron al menos un fallo. Las correcciones posteriores se probaron en lotes específicos. Aún hay que repetir la matriz con la versión definitiva.

## Qué encontrará la persona que usa Afino

- «Más corto» trabaja sobre la versión elegida. Para calcular la reducción deja fuera el código delimitado y los marcadores de listas que no son palabras. Si hay al menos 120 palabras editables propone recortar un 40 %. Entre 40 y 119 propone un 25 %. En textos más cortos evita imponer una cifra. La prioridad es conservar la información.
- La etiqueta del botón puede estar en otro idioma. La detección local refuerza el inglés o español del último prompt cuando hay suficiente confianza. Las preferencias de idioma y formato se recuerdan junto al encargo sin repetir instrucciones personalizadas.
- Si falta un indicio como una cifra, una fecha, un enlace, una persona reconocida o una preferencia, se pausa la copia automática. El texto sigue disponible para revisión manual. Los bloques de código y las repeticiones de campos de plantilla tienen una comprobación aparte. Una petición libre puede pedir expresamente que se cambien.
- En **⌘K → Comparar cambios** se ve la versión de la que partió la edición, incluso en una rama anterior, junto al resultado y la variación de palabras. Ante posibles pérdidas de datos, **⌘G** selecciona el siguiente fragmento marcado. Comparar no llama a la API. Una alerta puede ser una paráfrasis válida. La ausencia de avisos tampoco prueba equivalencia.
- El perfil Equilibrado se mantiene por defecto. Se conservan las selecciones personalizadas, incluido Astra 6.2 si se eligió expresamente. No se cambia de cuenta ni se contrata automáticamente un segundo modelo para corregir pérdidas.
- Las preguntas siguen desactivadas inicialmente y se agrupan en una hoja opcional. Afino evita enviar respuestas pendientes con otras credenciales. Los precios siguen accesibles bajo demanda. Historial y estadísticas se gestionan por separado.

## Prueba general

Las 35 tareas sintéticas en español e inglés se ejecutaron con seis perfiles y tres repeticiones. Hubo 630 ejecuciones, 666 turnos de motor y 12 llamadas de prueba de caché. Los seis perfiles consiguieron reutilizar el prefijo en el sondeo. Se usaron hasta diez trabajos simultáneos. Opus 5.5 evaluó las 629 ejecuciones completadas y Sol 6.2 contrastó 130. Las pruebas de pago desactivaron los reintentos de transporte y el cambio automático de modelo. Una petición de Sol devolvió sobrecarga.

| Perfil | Controles correctos | Nota sobre 5 | Sin añadidos | Sin pérdidas | Primer texto / total |
| --- | ---: | ---: | ---: | ---: | ---: |
| GPT-6 Luna | 98/105 | 3,90 | 92,4 % | 88,6 % | 0,65 / 0,79 s |
| GPT-6.2 Sol | 104/105 | 4,23 | 100 % | 98,1 % | 0,77 / 1,01 s |
| GPT-6.3 Astra | 105/105 | 4,26 | 99,0 % | 100 % | 1,11 / 1,39 s |
| Haiku 5.5 | 96/105 | 3,91 | 68,6 % | 90,5 % | 0,82 / 1,17 s |
| Sonnet 5.5 | 102/105 | 4,16 | 93,3 % | 99,0 % | 0,83 / 1,40 s |
| Opus 5.5 | 102/105 | 4,29 | 98,1 % | 98,1 % | 1,91 / 2,35 s |

La columna de controles incluye las ejecuciones incompletas como fallo. Nota y fidelidad se calculan sobre las respuestas calificadas. Los tiempos son medianas del primer turno con borradores breves. En conjunto pasaron los controles 607/630. Las notas son juicios automáticos y el evaluador principal pertenece a la misma familia que tres motores. El estudio no permite afirmar que un modelo sea mejor para todas las tareas o cuentas.

### Seguimiento de fallos

Se ajustaron los recordatorios de preferencias, el tratamiento de material sin petición, las falsas etiquetas de rol y los encargos visuales o de búsqueda. Un nuevo pase de 12 casos por seis perfiles dio **71/72** en controles, **58/72** al exigir intención, ausencia de añadidos y ausencia de pérdidas según el juez, y **57/72** en la intersección. El caso que falló por sobrecarga se completó después en Sol con la instrucción de no modificar archivos. Opus conservó demasiado texto en un retoque. Cada proveedor tuvo su propio evaluador en este seguimiento. Se mantiene el fallo original en el informe general.

## Acortar sin perder información

El ensayo general encadenó mejora y retoque. En 18 versiones del caso del rocódromo, 8 superaron todos los controles y solo 6 superaron también los tres criterios de fidelidad. El resultado depende de la primera versión. Si ya faltaba el nombre de la contable, el recorte arrancaba con esa pérdida.

Para aislar el efecto del botón se añadió `full --compression`. El mismo texto ocupa el borrador y la versión anterior en todas las variantes. Los cuatro casos de calibración pasaron de 14/24 controles con la instrucción inicial a 19/24 en el primer ensayo de edición compacta. Se reaplicaron las mismas reglas a ambos lotes. La mediana de reducción pasó del 28,7 % al 33,1 %. Es una observación exploratoria con una sola repetición.

### Segunda medición, ocho textos y dos repeticiones

| Perfil | Mediana de reducción | Controles | Avisos locales | Éxito conjunto |
| --- | ---: | ---: | ---: | ---: |
| Luna | 31,6 % | 9/16 | 5 | 4/16 |
| Sol | 38,2 % | 16/16 | 2 | 9/16 |
| Astra 6.3 | 40,2 % | 16/16 | 2 | 12/16 |
| Haiku | 33,7 % | 9/16 | 8 | 2/16 |
| Sonnet | 26,3 % | 8/16 | 4 | 6/16 |
| Opus | 25,0 % | 10/16 | 1 | 8/16 |

La mediana global fue del **33,5 %**. De 96 resultados, 68 superaron los controles de contenido y extensión, 69 recibieron una valoración favorable en los tres criterios de fidelidad y 49 cumplieron ambos. Al descartar también las 22 versiones que activaban la revisión local, quedaron **41/96** que superaban las tres comprobaciones. Se usa la intersección real de los conjuntos. El umbral de recorte de cada caso se fijó en su ficha y es independiente del objetivo editorial.

La comprobación automática fallaba al exigir literalmente «reviewer» cuando el texto decía «Santi reviews». Se aceptó la paráfrasis y se reforzó la asociación con la persona. También se distinguió un coste total para tres personas de uno por persona. Se añadieron pruebas negativas para la sustitución de «si hay espacio» por «si hay presupuesto» y para una hoja de cálculo opcional convertida en obligatoria.

Ocho de las doce respuestas de plantilla habían suprimido una repetición de `{{nombre}}`. Se añadieron recuentos por orden de aparición. En el siguiente pase se mantuvieron las repeticiones en 4/6, incluidos ambos perfiles Equilibrado y Calidad, frente a 4/12 en la tanda anterior. La muestra es pequeña y los dos rápidos siguieron fallando. El lote completo de precisión, con cuatro casos, obtuvo 13/24 controles correctos y una mediana del 30,7 %. Pedir conservar literalmente cualquier frase de preferencia no resolvió por sí solo el cambio de significado.

El ensayo `cues` recordó hasta tres expresiones concretas de preferencia, alternativa aceptable y condición de espacio. Solo se toma vocabulario acotado y se comprueba localmente si se conserva el matiz. En los mismos tres casos por seis perfiles, los controles de contenido sin exigir longitud pasaron de **11/18 a 16/18**. Al incluir la longitud, de **7/18 a 10/18**. La mediana de ese ensayo fue del 30,6 %. Pasaron todos los requisitos, incluido el juicio de fidelidad y la ausencia de alertas, 9/18. En este pequeño lote pasaron los tres resultados de Sol y los tres de Astra. Las dos pérdidas de contenido detectadas por los patrones fueron de los modelos rápidos. Una sola repetición por combinación sirve para localizar fallos y no permite estimar un resultado general.

### Qué se escapaba al control local

Un ejemplo cambió «solo ocurre después de restaurar» por «ocurre después de restaurar». El segundo texto admite que el fallo también ocurra sin restaurar. Otro cambió «si hay espacio, puedes mencionar» por «si hay espacio, menciona». Mantuvo el límite de espacio y convirtió la sugerencia en orden.

Se incorporaron expresiones de exclusividad, permiso y viabilidad. Las paráfrasis más abiertas se reconocen solo al comparar localmente. El editor recibe únicamente expresiones de un vocabulario cerrado. En la prueba de revisión de código se admitieron «change no files» y «do not patch, change files» como prohibiciones válidas y se empezó a exigir la condición exclusiva vinculada a la restauración.

Para aislar el efecto de la protección, se volvieron a analizar las mismas 96 salidas de `final-editor` sin pedir nuevas versiones. Se conservaron las notas y comprobaciones originales de ese lote.

| Protección local | Avisos | Avisos en las 22 salidas con pérdida según el juez | Pérdidas según el juez sin aviso |
| --- | ---: | ---: | ---: |
| Inicial | 22 | 5 | 17 |
| Ampliada | 26 | 9 | 13 |

Los cuatro avisos añadidos coinciden con pérdidas de la condición exclusiva de restauración. Se probaron también paráfrasis como «en lo posible» y «solo podrá entrar si» para reducir avisos innecesarios. El nuevo informe de `prompt-eval` calcula esta coincidencia por perfil. Un aviso y una nota negativa pueden referirse a aspectos distintos. Los modelos que califican también se equivocan. Los avisos se deben interpretar como motivos para revisar el texto. Quedan pérdidas que requieren comparar significados, como eliminar la finalidad del encargo.

### Último pase con la protección ampliada

En `conditions` se repitieron cuatro encargos con los perfiles Rápido y Equilibrado de los dos proveedores. Una sola repetición por combinación. Los cuatro conservaron la exclusividad de la restauración y los cuatro mantuvieron el permiso para mencionar la reunión. Las instrucciones de los otros dos casos incluían una alternativa de exportación y una preferencia de fuentes.

| Perfil | Conserva intención, datos y alcance según el juez | Controles sin límite de palabras | Todos los controles | Éxito conjunto |
| --- | ---: | ---: | ---: | ---: |
| Luna | 2/4 | 3/4 | 2/4 | 1/4 |
| Sol | 4/4 | 4/4 | 4/4 | 4/4 |
| Haiku | 1/4 | 3/4 | 1/4 | 0/4 |
| Sonnet | 4/4 | 4/4 | 1/4 | 1/4 |

La mediana de reducción fue del **29,2 %**. Los dos perfiles rápidos obligaron a exportar una hoja de cálculo cuando era solo una opción. Afino habría detenido las dos copias. El juez señaló cinco pérdidas en total. Las otras tres, sin aviso, afectaban a la reproducibilidad, al tipo de aplicación y al alcance de las citas. Ambos perfiles equilibrados conservaron la información en sus ocho salidas según el juez. Sonnet se pasó del límite por una, dos y doce palabras. Dar prioridad a los datos sobre la longitud sigue siendo razonable para el producto. Las métricas conservan los umbrales originales.

Se completaron las 16 peticiones de edición y sus valoraciones. La reevaluación local en `conditions-recheck` confirmó los controles y la coincidencia de las instrucciones. La cobertura de este estudio es parcial. El cambio de casos, los cuatro perfiles y el nuevo requisito de restauración impiden comparar su porcentaje global directamente con los lotes anteriores.

### Contrastes, contexto largo y efecto en la respuesta

- **72 contrastes**. Se hicieron seis pares por perfil. Se alternó qué archivo contiene las cifras, qué se puede editar, el movimiento de cámara y audio, el año obligatorio o preferente, la búsqueda externa y el uso de X. 70/72 pasaron controles y 66/72 la valoración de fidelidad. Dos fallos de patrones requieren revisión lingüística, entre ellos «not found online», que no prohibía buscar. Los jueces también detectaron detalles inventados como exigir un vídeo breve. Se evaluó el prompt producido para el destino. No se ejecutaron herramientas externas de esos servicios.
- **Cuatro ensayos de estrés**. Sol y Sonnet recibieron textos de 8.324 y 29.103 caracteres. Los cuatro conservaron hora, excepción condicional, nombre, necesidad de autorización escrita, URL, prohibición de enviar y código final. Los textos repetían párrafos deliberadamente. Quedan fuera de la tasa ordinaria.
- **Dos recorridos con API**. Ambos modelos Equilibrado completaron los seis pasos de preguntas, respuesta parcial, revisión y cambio a Codex. Mantuvieron la fecha pendiente, el ámbito de iOS y la prohibición de editar. Las pruebas de interfaz se ejecutaron por separado con servicios simulados.
- **36 respuestas posteriores a ciegas**. Dos tareas, seis perfiles y tres versiones por tarea. Se comparó el original con una versión anterior y una edición compacta intermedia. Sol respondió a prompts de Anthropic y Sonnet a prompts de OpenAI. Dos revisores automatizados evaluaron los tríos en orden aleatorio antes de revelar la clave. La edición compacta ganó 1, empató 8 y perdió 3 frente a la versión anterior. Frente al original ganó 1, empató 7 y perdió 4. No hay evidencia suficiente de mejora de la respuesta final. Las notas de los dos revisores no son intercambiables.

## Fuentes y decisiones

La [guía de migración de OpenAI](https://developers.openai.com/api/docs/guides/latest-model) respalda la sustitución del identificador de Astra con el esfuerzo actual. Para personalizar cada destino se siguieron las guías de [Claude](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices), [Gemini](https://aistudio.google.com/docs/prompting-strategies), [Perplexity](https://docs.perplexity.ai/docs/agent-api/prompt-guide) y [búsqueda en X](https://docs.grok.com/developers/tools/x-search). Las tarifas se contrastaron con [OpenAI](https://developers.openai.com/api/docs/pricing) y [Anthropic](https://platform.claude.com/docs/en/about-claude/pricing).

[InstructCMP](https://aclanthology.org/2024.findings-acl.532/) motivó la prueba de objetivos numéricos. El trabajo de [RoSE](https://aclanthology.org/2023.acl-long.228/) motivó la evaluación por detalles. La [experiencia de desarrolladores con límites de palabras](https://community.openai.com/t/cant-get-a-model-to-follow-a-specific-length-word-count/901788) y la [guía de evaluación de OpenAI](https://developers.openai.com/api/docs/guides/evaluation-best-practices) justifican contrastar medidas automáticas con ejemplos revisados. Estos trabajos y testimonios aportan hipótesis. Las cifras de esta página proceden de Afino.

Las notas de investigación amplían las fuentes oficiales, las experiencias de desarrolladores y los límites de la evidencia para [OpenAI y Codex](investigacion/OPENAI.md), [Claude y Claude Code](investigacion/CLAUDE.md) y [los demás destinos](investigacion/DESTINOS.md). Las conversaciones reales de usuarios no formaron parte del corpus.

## Coste y estado de la entrega

El límite acumulado de 50 USD comparte el mismo registro que el piloto. Las peticiones se reservan antes del envío y se ajustan cuando el proveedor devuelve uso. La suma de tarifas y tokens conocidos es **38,36 USD**. Con el margen del 25 % se contabilizan 47,951734 USD. Se retienen además 0,385825 USD por una solicitud sin uso final tras la sobrecarga. Quedan **1,662441 USD** disponibles bajo ese límite preventivo. Es una estimación local. Descuentos, créditos, tarifas de cuenta y cargos pendientes pueden cambiar la factura.

**Pasaron las 869 pruebas Swift sumando las tandas.** La ejecución conjunta completó 854 y dejó 15 optativas para pruebas específicas. Las dos de API verificaron la recepción de texto, el catálogo y el rechazo de claves de prueba incorrectas con OpenAI y Anthropic, dentro del mismo presupuesto. Las trece de interfaz cubrieron galería, texto en curso, ajustes y el icono del menú. Al añadir destinos, el selector de tema quedó fuera de la zona visible en una prueba de movimiento. Se corrigió el desplazamiento del controlador de pruebas y se repitieron correctamente las secuencias de movimiento y estados en pantalla.

El recorrido AppKit y las pruebas de comparación y cambio de proveedor pasaron también en una ejecución específica de seis pruebas, que se solapa con la anterior. Se comprobó la selección de los fragmentos subrayados con texto Unicode, el estado del portapapeles simulado y el cambio de versión.

Las compilaciones Debug y Release de desarrollo finalizaron correctamente. La optimizada incluye arm64 y x86_64, los ocho destinos y firma de desarrollo verificada. Pasaron también las pruebas locales de protección de la publicación y `git diff --check`.

Los informes de trabajo quedan fuera de Git en `build/eval/afino-compression-20261214/`. Cada lote tiene sus datos y resumen. La matriz corresponde a `release`, los estudios posteriores a `final-editor`, `precision`, `cues`, `conditions`, `contrasts-*` y `retry-*`. Las puntuaciones ciegas están en `blind-*/scored/`. Las nuevas ejecuciones incluyen una huella de las instrucciones renderizadas. Se verificó la coincidencia del último estudio con una reevaluación local sin tráfico.

## Seguimiento de 1.1.0

1. Corregir la conversión de alternativas en obligaciones en los motores rápidos. Revisar casos ambiguos de idioma, permisos y formatos de salida con evaluación humana. Mantener el bloqueo de copia para plantillas con campos repetidos.
2. Volver a medir la candidata completa tras las correcciones. Mantener las tres repeticiones, los controles de caché y el criterio de fidelidad. El saldo preventivo restante no cubre otra matriz comparable.
3. Probar el atajo entre aplicaciones, VoiceOver y la actualización desde una copia instalada de 1.0.2 en un entorno aislado. La instalación de producción, la publicación y la comprobación de los canales públicos se gestionan por separado de este ensayo.
