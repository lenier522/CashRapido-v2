# Registro de cambios — CashRapido

<!-- 
  INSTRUCCIONES:
  - Cada versión va en un bloque "## [X.Y.Z] – AAAA-MM-DD".
  - Debajo pon los cambios con "- Descripción del cambio".
  - La versión más reciente va PRIMERO (arriba del todo).
  - Este archivo se lee directamente desde la app: respeta el formato exacto.
-->

## [2.12.5] – 2026-12-17

- Los respaldos locales y la copia en la nube ahora incluyen las metas de ahorro y el historial de patrimonio neto, para que no se pierdan al restaurar en otro teléfono.
- Presupuestos por categoría: el gasto del mes se convierte a la moneda principal antes de compararlo con el presupuesto (ya no se suman CUP, USD y EUR como si valieran lo mismo).
- Al restaurar una copia local o de Google Drive, también se cierra el historial del asistente IA antes de reemplazar los archivos, para evitar datos viejos o dañados después de restaurar.
- Metas de ahorro: avisos al llegar al 50%, 75% y 100%, y sugerencia de ahorro mensual con fecha estimada para cumplir la meta.
- Patrimonio neto: la foto del mes se guarda automáticamente (y se actualiza el último día del mes).
- Importación de estados de cuenta: opción para mapear manualmente las columnas del CSV antes de importar.
- Estadísticas: la barra y la gráfica de presupuesto respetan la moneda filtrada; el diálogo de edición indica que el presupuesto se guarda en la moneda principal.
- Corrección del calendario de estadísticas en meses con cambio de hora: el último día del mes ya no desaparece y la selección de día funciona correctamente después del cambio.
- La vista semanal de estadísticas ya no omite el lunes ni desplaza las barras un día.
- Importación de estados de cuenta: el importe del archivo se convierte a la moneda de la cuenta antes de guardarlo (antes un extracto en USD a una cuenta CUP sumaba el número sin convertir).
- Patrimonio neto: el recorte automático a 120 fotos ya no borra registros recientes tras sincronizar o restaurar desde la nube.
- Transferencias entre cuentas: si una cuenta está bloqueada por la prueba, ahora se muestra un aviso en lugar de fallar en silencio; las cuentas bloqueadas ya no aparecen como destino.

## [2.11.1] – 2026-12-13

- Vencimiento de licencias con fecha y hora exactas, sin duplicar la duración (antes un plan mensual duraba 60 días por error). Verificar una compra no reinicia el conteo. La fecha se muestra con hora en Licencias y en los detalles de la cuenta.
- Metas de ahorro con objetivo, progreso, fecha límite opcional y aportes o retiros, accesibles desde Perfil → Funciones principales. Se pueden crear y editar, pero no eliminar.
- Importación de estados de cuenta CSV y OFX/QFX con vista previa, categorización automática y detección de duplicados.
- Dashboard de patrimonio neto que suma cuentas, inventario a precio de venta y préstamos por cobrar.
- Foto mensual del patrimonio con gráfico de evolución de los últimos 12 meses.
- Programación del modo oscuro con hora de inicio y fin, incluso en franjas que cruzan medianoche.
- Textos nuevos en español, inglés y francés.

## [2.11.0] – 2026-12-13

- Envío de informes por correo desde Estadísticas, Mi Cuenta, Cierres del negocio y Reportes de préstamos, con el PDF/Excel adjunto o el selector nativo como respaldo.
- Alertas persistentes cuando una categoría alcanza el 80 % o supera su presupuesto mensual, con acción rápida "Ver gastos".
- Interruptor para activar o desactivar las alertas de presupuesto en la configuración de notificaciones.
- Las alertas de presupuesto no se repiten dentro del mismo mes y se reinician al cambiar de mes.
- El nombre de la categoría en la alerta se muestra en el idioma activo (español, inglés o francés).

## [2.10.2] – 2026-11-28

- Fotos de recibo para gastos personales y del negocio: cámara o galería, vista previa con zoom y sincronización en la nube.
- Historial de tasas de cambio con fecha, valor y variación porcentual.
- Envío de informes a WhatsApp desde estadísticas, préstamos, cierres del negocio y exportación en PDF.
- Respaldo cifrado controlado por el usuario: archivos `.crbak` con AES-256 y contraseña elegida al crear y al restaurar.
- Cifrado, descifrado y compresión de respaldos en segundo plano para evitar bloqueos de la interfaz.
- El menú de acciones de los gastos del negocio se muestra al final de la tarjeta.

## [2.9.14] - 2026-11-17

- Historial de tasas de cambio con fecha, valor y variación porcentual, disponible en Ajustes.

## [2.8.47] – 2026-11-15

- Se corrigieron errores menores.


## [2.8.45] – 2026-11-14

- Nuevo diseño
- Prueba gratuita ampliada a 7 días.
- Al terminar la prueba, los datos no se borran: se conservan y quedan bloqueados hasta activar un plan.
- Historial de tickets de soporte.
- Mejoras de rendimiento.

## [1.26.61] – 2026-10-12

- Error en permisos de transfermovil corregido.

## [1.26.60] – 2026-10-05

- Correccion de errores

## [1.26.55] – 2026-09-21

- Credito asignado al modulo de negocio a partir de las cuentas personales.
- Ahora podran eliminar y editar todas las transacciones(antes solo para las 5 recientes)
- IA, se actualizo la interfaz , se corrigieron errores en la fecha de las conversaciones, se agregaron mensajes de acceso rapido.
- Se agregaron 2 nuevos widgets (Estadisticas y dias de rachas).
- Correccion menor de errores.


## [1.25.30] – 2026-09-06

- Promocion por fin de Verano, 24 Horas totalmente gratis la app.
- Arreglos en el modulo de Prstamos.
- Mejorado el modulo de Negocio.
- Ahora se puede agregar las ganacias netas del negocio a la cuenta personal

## [1.24.23] – 2026-08-26

- Cambios menores

## [1.23.51] – 2026-06-27

- Nuevas mejoras en el modulo de negocio para la proxima versión:
- Se podrán crear categorias y subcategorias para asociar a los productos.
- Al crear un nuevo producto podrá seleccionar la unidad de medida del producto(Unidades, Kg, libras, litros y gramos). Tambien podrá registrar el producto con el codigo de barra al escanearlo en la misma app, podrá agregarle gastos adicionales como transportación.
- El codigo SKU del producto lo genera automaticamente con los datos del producto como nombre, fecha, cantidad entre otros.
- Se mejoró visualmente el apartado de gastos fijos, estos se podrán editar y eliminar ahora.
- Al generar un cierre estos vienen con más datos como, productos, ventas, metodos de pago etc, tambien se genera el reporte en pdf y excel.
- Nuevo*.Punto de equilibrio donde podrás saber si estás ganando o perdiendo dinero en tu negocio, esta nueva opcion viene con graficas interactivas, simulador de punto de equilibrio y muchas cosas más.
- Nuevo*. Gestion de vendedores para los negocios.


## [1.22.1] – 2026-06-24

- Cambios menores y correccion de errores.

## [1.21.6] – 2026-06-03

- Se agrego el modulo de prestamos.
- Se agrego captura de mas sms de transfermovil.
- Se corrigieron errores menores.

## [1.20.0] – 2026-05-15

- Se agregaron nuevos precios a las licencias.
- Se mejoró el modulo de negocio.
- En el modulo de negocio al crear una venta ahora puedes ingresar descuento, nombre del cliente, y metodos de pago.
- Al crear una compra podras compartirle el recivo x whatssap, correo, sms etc etc.
- Ahora los respaldos o copias de seguridad incluye el modulo de negocio.
- Ahora los reportes tanto Excel como Pdf incluye al modulo de negocio.
- Se agregaron 2 nuevas funcionalidades( Ingresos y Gastos Recurrentes ).
- Corrección de errores menores.

## [1.19.4] – 2026-05-08

- Se mejoraron las notificaciones. Ahora son mas personalizables.
- Se agregaron animaciones para un mejor fluido de toda la app.
- Se agregó transición en el modo oscuro de la app.
- Nuevo* . Se agregó la opción de elegir el formato de los números.

## [1.18.0] – 2026-05-03

- Detección de nuevos mensajes en Transfermovil.
- Identificar las cuentas de efectivo en el historial de transacciones.
- En las estadísticas se podran ver las cuentas por separadas.
- Al transferir de una cuenta a otra se podran definir una tasa de cambio siempre y cuando sean de monedas diferentes.
- NUEVO: Se agregó un gestor de moviiento en las tarjetas de la billetera para cambiarlas de posicion y definir cual es la tarjeta principal


## [1.17.3] – 2026-04-18

- Se agregaron mas licencias para el pago por Apklis.
- Se corrigieron errores.

## [1.16.3] – 2026-04-09

- La opcion de transfermovil ahora es accesible desde cualquier Plan.
- Las licencias tienen mas informacion.
- Nuevo(Se integro un sistema de rachas parecido a Duolingo)

## [1.15.5] – 2026-04-03

- Se corrigió el error con el pago de Apklis.

## [1.15.1] – 2026-03-28

- Agregadas nuevas Licencias.
- Se agrego una tasa de conversion.
- Se corrigieron errores al crear los reortes.


## [1.14.3] – 2026-03-27

- bugs

## [1.14.2] – 2026-03-27

- Implementado nuevo metodo de pago(Art-Pay).
- Corregidos algunos errores

## [1.13.6] – 2026-03-17

- Optimizacion de la App.
- Mejoras en el Tour al inicio.
- Las conversaciones con la Ai se guardaran ahora.
- Centro de Ayuda mejorado y ampliado.

## [1.12.2] – 2026-02-27

- Se corrigieron Algunos errores y mejorada la experiencia de usuario.

## [1.11.6] – 2026-02-04

- Se modificó el boton de navegacion.
- Se agregó el modulo de Negocio.
- Se otimizo la interfaz de transfermovil.
- Se corrigieron errores menores.


## [1.10.3] – 2026-01-28

- Se agrego la vinculacion a los mensajes de transfermovil.
- Se agregaron la opcion de poner widgets al inicio en el mobil.
- Se corrigieron errores menores.

## [1.9.0] – 2026-01-17

- Bugs

## [1.8.2] – 2026-01-11

- Se redujo el tamaño de la app significativamente.
- Se actualizó el Centro de Ayuda.
- Para los que ya utilizan la app. Recuerden hacer respaldos de seguridad, ya q tienen q desintalar la version antigua e instalar la nueva.

## [1.7.8] – 2026-01-09

- Bugs

## [1.7.5] – 2026-01-05

- Se corrigió errores de visualización y sobreposición de componentes.
- Se agregaron nuevas categorias disponibles.

## [1.6.2] – 2025-12-30

- Se eliminaron las opciones de Recargar y Pedir.
- Se arregló la sincronización con Google Drive.
- Se agregó la opción de Editar y Eliminar las transacciones.
- Se corrigieron errores en el scanner de las tarjetas al crearlas.
Felices navidad APP Gratuita.

## [1.5.1] – 2025-12-25

- Primer release pública.
