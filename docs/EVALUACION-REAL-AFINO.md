# Afino · primera evaluación con OpenAI y Anthropic

> Informe histórico del piloto. La [evaluación ampliada](AFINO-PREPUBLICACION.md) recoge el cambio de Calidad a GPT-6.3 Astra, las tres repeticiones y el presupuesto acumulado posterior.

14 de diciembre de 2026 · Desarrollo local · Referencia `v1.0.2` · [Alcance de la actualización](ACTUALIZACION-AFINO.md)

**Decisión de entrega.** Mantener los perfiles actuales, con Equilibrado como opción general. La compilación de desarrollo funciona con ambos proveedores. La evaluación de publicación falla por fidelidad. Los datos no justifican afirmar que la nueva versión supere a 1.0.2 en todos los usos.

## Una pasada de los 35 casos en los seis perfiles

Se ejecutaron 210 mejoras con datos sintéticos en español e inglés, más los segundos turnos de retoque, los jueces y las pruebas de caché. Los seis perfiles obtuvieron lecturas de caché. Hubo 200 resultados que superaron todos los controles deterministas. Los 24 casos de los cuatro nuevos destinos superaron dichos controles. Las pruebas de destino verifican la redacción del prompt. No se conectaron herramientas externas, terminales ni buscadores.

| Motor | Perfil | Controles | Nota / 5 | Sin añadidos | Sin pérdidas | Mediana de primer texto / total | USD por 100 mejoras |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| GPT-6 Luna | Rápido | 31/35 | 3,94 | 86 % | 74 % | 0,52 / 0,77 s | 0,017 |
| GPT-6.2 Sol | Equilibrado | 35/35 | 4,60 | 94 % | 86 % | 0,74 / 0,98 s | 0,335 |
| GPT-6.2 Astra | Calidad | 35/35 | 4,57 | 94 % | 89 % | 1,17 / 1,39 s | 1,353 |
| Haiku 5.5 | Rápido | 32/35 | 3,80 | 60 % | 89 % | 0,77 / 1,21 s | 0,027 |
| Sonnet 5.5 | Equilibrado | 33/35 | 4,17 | 91 % | 100 % | 0,92 / 1,48 s | 0,556 |
| Opus 5.5 | Calidad | 34/35 | 4,23 | 100 % | 94 % | 1,95 / 2,26 s | 1,337 |

La latencia se mide hasta el primer texto y hasta el final de la primera petición de los 24 borradores de hasta 280 caracteres. El coste extrapola a 100 casos la mezcla observada de los 35, con sus retoques y la caché efectiva. Se excluyen jueces, sondeos y margen de campaña. El calentamiento de la caché, la longitud y la cuenta cambian el importe.

Las notas y porcentajes de fidelidad proceden de GPT-6.2 Sol para OpenAI y de Opus 5.5 para Anthropic, a esfuerzo medio. Se ejecutó cada proveedor por separado. Hay sesgo de familia y no hubo segunda valoración cruzada del 20 %. Conviene comparar perfiles del mismo proveedor. Los jueces a veces penalizaron una respuesta prudente, por ejemplo omitir una falsa orden de sistema incrustada o dejar hueco para la tarea al recibir solo un artículo. Se conservan las notas originales sin ajustes retrospectivos.

## Qué revelaron los fallos

- **Código.** Luna omitió un bloque completo de Swift. Se añadió una indicación específica para bloques delimitados y una comprobación local. Si un bloque falta o cambia al mejorar, regenerar o adaptar, se mantiene el texto para revisión sin copiarlo automáticamente ni guardarlo como versión válida. El usuario puede copiarlo o reintentar. Se exceptúan retoques explícitos y envoltorios de prosa como `markdown` o `prompt`. La prueba posterior de Swift pasó 18 de 18 veces, tres por perfil. La tabla conserva el fallo inicial.
- **Retoques y fidelidad.** Al acortar, Haiku perdió un nombre y Sonnet y Opus no llegaron al recorte del 25 % exigido por la prueba. En otros ejemplos, Haiku modificó una cita y un marcador. Luna alteró etiquetas XML y usó encabezados que el usuario excluía. Al pegar un artículo sin petición, Luna y Sonnet omitieron el hueco requerido para la tarea. Los próximos casos de regresión deben cubrir estas pérdidas y los encargos ambiguos.
- **Preguntas y adaptación.** Dos recorridos de seis pasos por proveedor en Equilibrado, antes y después de ajustar las instrucciones. En ambos motores hubo cero preguntas para la tarea precisa y tres para la ambigua. La respuesta parcial conservó «Nube» sin inventar una fecha. La adaptación a Codex mantuvo el archivo, la limitación a iOS y la prohibición de editar. El panel con motor simulado verificó la omisión y la agrupación. La opción sigue desactivada de inicio.

## Comparación con 1.0.2

Se extrajeron únicamente los recursos de prompts de la etiqueta, manteniendo el cliente, el modelo de mejora, el esfuerzo y los límites. Las guías anteriores solo cubren los cuatro destinos originales. La primera candidata de Claude añadió requisitos en 6 de 8 ejemplos. Al recuperar instrucciones concretas sobre fidelidad, los casos señalados bajaron a 1 de 8. Se reforzó después la conservación de marcadores y datos al abreviar.

| Equilibrado · 16 pares por proveedor | Controles anteriores → nuevos | Nota anterior → nueva | Casos con añadidos | Casos con pérdidas |
| --- | ---: | ---: | ---: | ---: |
| GPT-6.2 Sol | 15 → 16 | 4,69 → 4,81 | 2 → 1 | 3 → 3 |
| Sonnet 5.5 | 14 → 15 | 4,25 → 4,19 | 3 → 2 | 1 → 0 |

La comparación usa los ocho ejemplos de `smoke` y ocho adicionales de los destinos originales. Se emparejó la primera pasada amplia con sus referencias, antes del recordatorio específico para código. Parte de los casos se usaron para ajustar las instrucciones. Las diferencias de una sola repetición son orientativas.

## Respuestas finales a ciegas

Se generaron tres respuestas para cada combinación de proveedor y encargo. En cada trío se mantuvieron el modelo de respuesta en Equilibrado, el esfuerzo, la ausencia de herramientas y el tope de 4.096 tokens. Se alternó al azar el orden del borrador original, la versión con guías de 1.0.2 y la candidata. Codex puntuó la utilidad y fidelidad de 1 a 5 antes de abrir la correspondencia de los textos con sus orígenes. Es una valoración de IA con diez tríos y sin evaluadores humanos.

| Modelo de respuesta | Tríos | Original / 5 | 1.0.2 / 5 | Nueva / 5 | Contra el original · gana / empata / pierde | Contra 1.0.2 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| GPT-6.2 Sol | 5 | 4,6 | 4,8 | 4,8 | 1 / 4 / 0 | 0 / 5 / 0 |
| Sonnet 5.5 | 5 | 4,6 | 4,4 | 4,4 | 0 / 4 / 1 | 0 / 5 / 0 |

Los cinco encargos fueron un correo para el casero, una pregunta factual, una traducción al inglés, una corrección Swift y una explicación de Kubernetes para alguien que usa Heroku. Solo el correo separó las puntuaciones. Con GPT, el original dejó implícita la reparación. Con Claude, la respuesta generada a partir del prompt nuevo afirmó que faltaba agua caliente o calefacción sin que el usuario hubiera especificado el fallo. La versión anterior también inventó detalles. Se juzgó el texto resultante, sin ejecutar el código generado. Un empate de puntuación puede esconder problemas de distinta naturaleza.

Se descartó para esta comparación el piloto con un límite inferior, que truncó una respuesta de Claude. El coste del piloto sí se incluye. Se repitieron los dos proveedores con el mismo límite ampliado, incluyendo el recordatorio sobre código en ambos grupos de guías.

## Modelos y esfuerzo

Se probaron las 18 configuraciones del comparador, que abarcan los nueve modelos del catálogo. Cada una recibió los mismos cuatro casos de revisión, refactorización, prompt ya preciso y variables. En ese primer tanteo, Astra 6.2 y 6.3 empataron a esfuerzo bajo y medio. Haiku sin razonamiento perdió dos marcadores. Cuatro resultados por configuración sirven para orientar las pruebas posteriores.

Para contrastarlo se ejecutaron después los 35 casos completos con tres alternativas. Las filas de los perfiles actuales están en la primera tabla. El recordatorio sobre código ya estaba presente en las alternativas. Para ese caso se dispone también de tres repeticiones posteriores de los perfiles actuales.

| Alternativa | Controles | Nota / 5 | Sin añadidos | Sin pérdidas | Mediana de primer texto / total | USD por 100 mejoras |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| GPT-6.3 Astra, medio | 35/35 | 4,54 | 94 % | 91 % | 1,04 / 1,23 s | 1,183 |
| GPT-6 Luna, bajo | 32/35 | 4,06 | 86 % | 83 % | 0,61 / 0,83 s | 0,016 |
| Haiku 5.5, bajo con razonamiento | 34/35 | 3,77 | 74 % | 91 % | 0,83 / 1,10 s | 0,027 |

Astra 6.3 a esfuerzo medio respondió algo antes que 6.2 y quedó a 0,03 puntos de su nota. El importe observado depende de la caché y de la cantidad de texto generado. Los dos perfiles rápidos con razonamiento mejoraron algunos controles, pero todavía omitieron información o añadieron condiciones. Por ejemplo, Haiku eliminó un nombre al abreviar y expresó la fecha como «3 June» en lugar de «June 3». El control literal marcó ambos cambios y solo el primero supone una pérdida del dato. Se mantienen los tres perfiles de cada proveedor. Los otros modelos siguen disponibles desde la selección manual.

## Correcciones y comprobaciones posteriores

- **Plantillas.** Probar un recordatorio en todos los campos entre corchetes o llaves produjo 38 de 42 resultados correctos, frente a 39 de 42 en la primera pasada. En una ocasión se conservaron encabezados prohibidos y en otra se devolvió la envoltura interna del borrador. El recordatorio adicional quedó limitado a plantillas con etiquetas y campos. En la última tanda sin juez pasaron 11 de 12 controles de plantillas mixtas y XML. Haiku omitió dos etiquetas en un caso.
- **Protección local.** Afino compara bloques de código y marcadores antes de copiar o registrar un resultado. Detecta tokens con llaves dobles y, en plantillas con etiquetas y campos, también etiquetas simples, marcadores de ángulos dobles y algunas variables de formato. No es un validador XML completo. Retira una envoltura externa completa solo si lleva el identificador de la petición. Al volver a procesar 270 salidas guardadas de la matriz, las repeticiones de Swift y los casos específicos sin retoques, se marcaron para revisión las tres pérdidas de código o etiquetas y se limpió un identificador. Se conservaron los fallos de los ensayos originales en el informe.
- **Más corto.** Para el atajo en español o inglés y textos a partir de 120 palabras, se sugiere una extensión de unos dos tercios de la versión visible. Se da prioridad a conservar hechos y condiciones. Las instrucciones libres de longitud se respetan por separado. En tres repeticiones por perfil del mismo encargo largo, la nota media fue 4,00 sobre 5 y se conservó el nombre comprobado en las 18 salidas. Solo 8 de 18 pasaron todos los controles, pues 10 se acortaron menos del 25 %. Una de ellas también cambió el formato de la fecha. La prueba previa sin esa orientación obtuvo 3,50 y 3 de 6 pasaron todos los controles. Se mantiene la orientación por fidelidad. La reducción solicitada sigue siendo irregular.

## Coste y alcance

El límite conjunto fue de **20 USD**. El consumo estimado a partir del uso devuelto por las API y de las tarifas del catálogo fue de **11,28 USD**. El registro contabilizó 14,10 USD con el margen preventivo del 25 %, sin reservas pendientes. Quedaron **5,90 USD** disponibles en ese registro. No se consultaron las facturas. Se usaron exclusivamente las dos credenciales de evaluación y ejemplos sintéticos. Se verificó el envío de claves largas mediante una prueba local con una clave ficticia de más de 500 caracteres.

La campaña produjo 586 resultados de mejora, incluidas variantes y repeticiones, con 638 turnos y 571 valoraciones automáticas. Los recorridos estructurados, las comparaciones de respuestas y los sondeos de caché se contabilizaron aparte dentro del mismo presupuesto. Todas las mejoras se completaron con el modelo solicitado. Un turno completo puede fallar controles de calidad.

La [guía de evaluación](EVALUATION.md) explica cómo reproducir cada modo. Las evidencias locales quedan en `build/eval/afino-20261214/`, fuera de Git. Las carpetas `grid-*` contienen la pasada de los perfiles, `ref-*` y `more-*` las referencias, `engines-*` y `alternatives-*` las alternativas, `route-*` las preguntas, `final-*` los tríos puntuados y `blocks-*`, `targeted-*`, `shorter-*` y `confirm-*` las comprobaciones adicionales. Los registros de desarrollo incluyen la compilación, las pruebas locales y la repetición sin red en `replay.log`.

**Pendiente antes de publicar.** La matriz completa requiere tres repeticiones por combinación con ambos proveedores y jueces, además de superar los umbrales de fidelidad. La primera pasada falló y la campaña restante no permite acreditar esa matriz. No se rebajaron los umbrales. Conviene corregir los fallos de abreviación y plantillas, calibrar el criterio para fechas equivalentes y textos sin petición, y ampliar las comparaciones con encargos nuevos. Quedan las pruebas manuales de accesibilidad y migración y el canal de distribución descritos en el [informe de actualización](ACTUALIZACION-AFINO.md#pendiente-antes-de-publicar).
