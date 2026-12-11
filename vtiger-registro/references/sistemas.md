# Sistemas y qué pedir en un reporte de caso

Se lee en el Paso 2c para decidir si un reporte de fallo trae lo suficiente y qué pedir si falta. Sale de los ~200 reportes de caso de 2026 (IGas, Ventas, Admon, Nómina). Los TT son ejemplos para consultar el reporte en el SVN.

## Reglas generales

- **Valor esperado contra valor obtenido.** Casi nunca viene. En diferencias, cálculos o reportes que no cuadran, pide las dos cifras (importe, litros, fecha, porcentaje) y el dato de entrada: fecha, turno, isla o posición, folio o serie.
- **Mensaje literal.** «Marca error», «Imagen 1: error» o «se adjunta evidencia» sin la imagen no sirven. Pide el texto exacto del mensaje, o la captura donde se lea.
- **Plantilla sin llenar.** Los textos `<Explicación del caso>`, `<Indicar en qué opción del menú...>` o `<Pantalla(s) del error>`, el campo Fecha vacío y «Revisar» en módulos afectados cuentan como faltantes.
- **Versión.** La tabla de módulos casi siempre trae los valores de la plantilla (1.0115, 1.0150, 1.0102...), que son la revisión del documento y no la versión del ejecutable. Pídela cuando la falla pueda depender de la versión: regresión después de actualizar, app de terminal o tablet, transmisor o licencia.
- **Ruta de base copiada.** `...\WorkDir\Martin\Falomir` y `...\Velarde\1703` aparecen en reportes de clientes distintos. Si la carpeta de la ruta no corresponde al cliente, señálalo.
- **Nombre de archivo copiado.** Ya se vio `20211612_TT43297` con otro cliente, y fechas imposibles como 20261409. Es una inconsistencia del Paso 2b.
- **No es fallo.** Una solicitud de capacitación, un requerimiento o una decisión del cliente (por ejemplo, redondear el IVA a su orden de compra) registrada como fallo se le comenta a Jorge. No se pide evidencia para eso.
- **Datos sensibles.** Si el texto trae contraseñas (SMTP, SYSDBA, AnyDesk, usuario web del cliente), pide que se quiten del documento y que el acceso vaya en el campo de acceso remoto. Nunca las copies al borrador.
- **Acceso y bases:** el acceso remoto suele ser AnyDesk, y las bases de respaldo están en `\\192.168.0.2\VersionesWin\WorkDir\<usuario>\...`.

## Cuando algo NO ocurre

No imprime, no envía, no timbra, no aparece, no genera. Nunca pidas la imagen de lo que no salió. Lo que sí puede existir:

- la pantalla justo después de la operación y el mensaje que muestre, aunque no muestre ninguno;
- el log del programa o del equipo (pide también dónde está);
- la configuración que aplica (impresora, SMTP sin contraseña, PAC, corte automático, XML o INI de la tablet);
- un caso igual que sí funciona, para comparar (otra terminal, otro dispensario, otro producto, otra cuenta de correo, la versión anterior);
- la consulta o el registro en la base que muestre que el dato existe (en «no aparece en el reporte»);
- un video del proceso, que en terminales e impresión es lo más útil.

## Por módulo

### Liquidaciones y turnos
Liquidaciones (Turnos > Liquidaciones), API de liquidaciones, precios del Administrador o Panel Cliente, inventario de aceites.
- **Fallas típicas:** precio anterior en la liquidación (TT100057); cambio de precio que no actualiza el corte (TT99986); póliza que no cuadra por centavos o por tipo de pago (TT103901); error al liquidar una isla sin ventas (TT104632); inventario de aceites que no se actualiza (TT102083).
- **Qué pedir:** isla, turno y fecha completos, la cifra esperada contra la obtenida y el mensaje literal. En precios, las fechas y horas de programación de precios, no solo el precio que se ve: TT100057 resultó del orden de programación.
- **Ambiente:** posiciones o mangueras duplicadas en la configuración (TT104784). Sale solo con los datos del cliente, así que hay que pedir la base.

### Panel Cliente, iGas Cliente y reportes
Reportes de corte, ventas por horario o por rango, transacciones, inventarios, catálogo de precios, entradas.
- **Fallas típicas:** cifras que no cuadran entre reportes (TT102427, TT106139); columna que desaparece después de actualizar (TT106224); precio con Aplicado=No (TT106457); entrada repetida o datos adicionales sin vincular (TT105203, TT106918).
- **Qué pedir:** las capturas de los dos reportes con el mismo rango y filtros, el corte impreso de ese turno y la ruta del menú. Si es una regresión, la versión actual y la anterior en la que sí salía.
- **«No aparece»:** la consulta o el registro en la base (por ejemplo DPVGMOVI) que demuestre que el dato existe.

### Facturación iGas (facele / PAC, CFDI, correo, cupones)
iGas Facturación (contado, crédito, globales, notas de crédito), facele, Facturación Cloud, API de tickets (G500), envío por correo.
- **Fallas típicas:** no timbra o no cancela (TT99123, TT106623); vale o cupón facturado con otro importe (TT98302, TT98809); no envía el correo (TT98437, TT107375); error al facturar un ticket G500 (TT98504); el XML no coincide con la pantalla (TT104947).
- **Qué pedir:** serie y folio o UUID, el mensaje literal del PAC o del SMTP, el XML generado, el cliente y la razón social exacta, y el producto con su clave y cantidad. En correo: servidor, puerto y proveedor (sin contraseña), y si otra cuenta sí envía.
- **Ambiente:** configuración SMTP o PAC, y razón social con caracteres especiales (TT106470).

### Facturación de Diversos, CxC, Contabilidad, IVA y Nómina (Ventas / Admon / Nómina)
Factura, nota de bonificación, carta porte, complementos de pago, recibos electrónicos, pólizas y su XML, DIOT, CxP, bancos, timbrado de nómina.
- **Fallas típicas:** timbrado rechazado por los datos (decimales, tasa exenta, retenciones); IEPS, IVA o redondeo mal calculados; fecha de timbrado distinta; la DIOT o el XML de la póliza no se generan; derechos de usuario que no dejan aplicar.
- **Qué pedir:** la opción del menú, el mensaje literal, el XML y PDF de la factura o NB (y de la original para comparar), la moneda, la tasa, la clave de producto y los importes. En pólizas, el número y el periodo. En nómina, el empleado, el periodo y el mensaje del timbrado.
- **Ojo:** algunos «fallos» son comportamiento correcto o una decisión del cliente (ISR en la DIOT de una importación, IVA a 4 decimales que rompe el timbrado). Coméntaselo a Jorge.

### Kiosco
iGas Kiosco (Windows), impresoras de tickets (Bixolon, EC-Line), cortes, tanques, multiisla.
- **Fallas típicas:** tickets en blanco después de actualizar Windows (TT107260); manchas en el ticket (TT108383); corte que no actualiza el precio; producto equivocado en el despacho; lentitud (TT98628).
- **Qué pedir:** qué kiosco y si pasa en los demás, el modelo de la impresora, la prueba de impresión desde Windows, la foto del ticket mal impreso (si sí sale algo), el error completo con la hora, y un video si es de interfaz.
- **Ambiente:** cuando falla un solo kiosco o empieza después de una actualización de Windows, es configuración o equipo. Workarounds en la configuración como `Igasmaster=no` (TT102313) apuntan a lo mismo.

### Despachadores, terminales Sunmi, tablets y dispensarios
App Despachadores (tablet o terminal Sunmi), iGas Drivers (QR), consola o controlador, dispensarios (Wayne, Team, UNIBOX), impresión (USB o integrada), tarjetas inteligentes, pinpad.
- **Fallas típicas:** no imprime el voucher o el cupón (TT108882, TT106917); basura en el ticket (TT106875); tarjeta «no existe» aunque el log tiene el código (TT107745); estado de la posición distinto a la trama (TT107808); sesión inválida con el QR (TT107809, TT108826).
- **Qué pedir:** la marca del dispensario y si pasa con otras marcas, la posición, el modelo y la versión de la app de la terminal o tablet, la configuración de la tablet (XML o INI), la forma de pago y el tipo de despacho (tanque lleno, por importe), y el log de la app o la trama. Como evidencia, un video del despacho y una venta igual en otra terminal o dispensario que sí funcione.
- **Ambiente:** depende casi siempre de la marca del dispensario, del equipo o de la configuración de la tablet. Pide la base y la configuración, o acceso remoto.

### Consola, Master, controlador y volumétrico
iGas Master, servicio Master Volumétrico, controlador 2.0, monitor volumétrico, licencias.
- **Fallas típicas:** el corte automático no se imprime con cambio de precio a mitad de turno (TT100241); la consulta de cortes volumétricos sale vacía (buen ejemplo de «no aparece», con esperado contra obtenido); la licencia no deja iniciar (TT106570); el log satura el disco (TT108009); error de folio al cambiar el precio (TT100472).
- **Qué pedir:** la fecha de la licencia en pantalla, el log del servicio (ruta y tamaño), el listado de entradas o cortes del mismo rango para comparar, y la configuración de corte automático e impresora.

### Transmisor (Pemex, Mobil)
- **Fallas típicas:** no envía (TT104091); «procesado con error» que en el portal aparece como procesado (TT100011); errores de layout o de columna (TT101193, TT105596).
- **Qué pedir:** la fecha del corte o día transmitido, la versión del transmisor y del layout, el mensaje literal, la respuesta o estado en el portal, y el log del transmisor con su ruta. Sin log ni fecha no se puede reproducir.

### Convertidor, JSON, Generador / Procesador de Layout y anexos 21 y 30
- **Fallas típicas:** nodo del JSON con un valor incorrecto (TT99363, TT106450); tickets facturados que aparecen sin facturar (TT107981); recepciones o entradas que no se relacionan (TT102075); el procesador lee solo una parte de los registros (TT103200) o no abre (TT97890).
- **Qué pedir:** el periodo, el JSON o XML generado señalando el nodo y el valor correcto, el archivo de entrada de ejemplo, los folios de la recepción o el ticket, y el texto del visor de eventos si no abre.

### iGas Web y Administrador, flotillas
- **Fallas típicas:** reporte sin datos o filtro por estación que no aplica (TT104763, TT105333); solo deja modificar la primera unidad (TT108827); no deja capturar la vigencia de tarjetas.
- **Qué pedir:** capturas de Web y Administrador con los mismos filtros, la estación y el rango, y el mensaje.

## Aclaraciones de Jorge

Correcciones que hizo Jorge a observaciones de la skill. Se aplican siempre:

- **TT108882, 09/12/2026:** no pidas la foto del voucher o ticket que no se imprimió. Pide el video o la pantalla después del despacho, la configuración de impresión de la terminal y una venta que sí imprima, para comparar.
- **TT108903, 10/12/2026:** si soporte va a revisar el caso en persona con el desarrollador, pide solo lo elemental para administrar el caso (folio, fecha y datos de forma del reporte), no la evidencia técnica (capturas, versión, configuración, log).
