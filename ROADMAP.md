# Roadmap - CashRapido

Mejoras y nuevas funcionalidades propuestas para futuras versiones.

**Leyenda:** ✅ Implementado · 🟡 Parcial · ⏳ Pendiente

---

## Resumen de estado

| # | Funcionalidad | Estado | Prioridad |
|---|---------------|:------:|:---------:|
| 1 | Metas de Ahorro | ✅ Implementado | Alta |
| 2 | Presupuestos vs Realidad | ✅ Implementado | Alta |
| 3 | Importación de Estados de Cuenta (CSV/OFX) | ✅ Implementado | Alta |
| 4 | Dashboard de Patrimonio Neto | ✅ Implementado | Media |
| 5 | Programación de Tema Oscuro | ✅ Implementado | Media |
| 6 | Escáner de Código de Barras para Productos | ✅ Implementado | Media |
| 7 | Envío de Reportes por Correo | ✅ Implementado | Media |
| 8 | Notificaciones de Presupuesto Excedido | ✅ Implementado | Alta |

---

## 1. Metas de Ahorro

**Estado:** ✅ Implementado | **Prioridad:** Alta

Implementado con un modelo Hive propio y una pantalla dedicada:

- `lib/models/saving_goal.dart` — `SavingGoal` (typeId 23) con `name`, `targetAmount`, `currentAmount`, `currency`, `deadline`, `createdAt` y `colorValue`; el progreso (`progress`, `progressPercent`, `remaining`, `isCompleted`) se deriva de los importes para no guardar estado duplicado.
- `lib/screens/savings_goals_screen.dart` — lista de metas con `CashCard` y `CashProgressBar`, creación/edición y diálogo para aportar o retirar dinero. Por decisión de producto no existe acción de eliminar. Muestra sugerencia de ahorro mensual y, cuando hay historial suficiente sin fecha límite, fecha estimada.
- `lib/models/saving_goal.dart` — calcula `suggestedMonthlySaving()` y `estimatedCompletionDate()` (por fecha límite divide el restante entre meses restantes; sin fecha límite estima solo tras >=30 días de aportes para evitar predicciones absurdas).
- Creación, edición y aportes en `AppProvider`: `addSavingGoal`, `updateSavingGoal` y `contributeToSavingGoal` (recorta los retiros para no bajar de cero), persistidos en la caja Hive `saving_goals`. Las metas no se pueden borrar.
- Notificaciones locales al cruzar 50 %, 75 % y 100 % (`NotificationService.showSavingsGoalMilestone`) con deduplicación por meta/nivel en `AppProvider`; también se evalúa al editar una meta.
- Acceso desde Perfil → Funciones principales, con textos en español, inglés y francés.

### Trabajo restante
- La sugerencia "sin fecha límite" se basa en el ritmo real de aportes de la meta (no en promedio de gastos del usuario).

---

## 2. Presupuestos vs Realidad

**Estado:** ✅ Implementado | **Prioridad:** Alta

Implementado dentro de `lib/screens/stats_screen.dart`:

- Gráfica mensual de presupuestos con `_buildBudgetChart` (máximo 6 categorías visibles).
- Comparación por categoría: presupuesto, gastado, restante/excedido y porcentaje usado.
- Barra de progreso con color dinámico mediante `_buildBudgetProgress` y `CashProgressBar`.
- Edición rápida del presupuesto desde la misma pantalla con `_showEditBudgetDialog`.
- Validación y avisos al registrar gastos que superan el 80% o el 100% del presupuesto en `lib/widgets/add_transaction_modal.dart`.
- La barra y la gráfica convierten el presupuesto a la moneda filtrada en Estadísticas, y el diálogo de edición aclara que el presupuesto se guarda en la moneda principal.

### Trabajo restante
- Ninguno funcional. La alerta persistente por notificación local está cubierta en el punto 8.

---

## 3. Importación de Estados de Cuenta (CSV/OFX)

**Estado:** ✅ Implementado | **Prioridad:** Alta

Implementado con un parser puro y una pantalla de vista previa:

- `lib/services/import_service.dart` — `ImportService.parse` autodetecta OFX/QFX por extensión o contenido y CSV en el resto de casos.
  - CSV: delimitador `,`, `;` o tabulador; encabezados reconocidos en español e inglés (`fecha`, `descripción`, `importe`, `moneda`, etc.); sin encabezado adivina el orden de descripción/importe; respeta comillas.
  - OFX: bloques `<STMTTRN>` con `TRNAMT`, `DTPOSTED`, `NAME`/`MEMO` y `CURDEF`, tolerante a archivos SGML sin cierre.
  - Importes: `(12.50)`, `-12,50`, `1.234,56`, `1,234.56`, símbolos de moneda; fechas ISO, `dd/MM/yyyy`, `yyyyMMdd`, rechazando fechas imposibles.
- `suggestCategoryId` sugiere la categoría por nombre o por un diccionario de palabras clave (es/en) filtrado por gasto o ingreso.
- `fingerprint` y `filterDuplicates` evitan reimportar movimientos ya registrados y duplicados internos del archivo.
- `lib/screens/statement_import_screen.dart` — selector con `file_picker`, decodificación UTF-8 con respaldo Latin-1, vista previa (máximo 50 filas), selección de cuenta de destino, importación con `bypassBalanceCheck` para no alterar el orden de los cargos, y gating con `canImportData`.

- Mapeo manual de columnas para CSV (el usuario puede reasignar fecha/descripción/importe/moneda y se recalcula la vista previa).

### Limitación conocida
- El archivo debe traer una columna de fecha reconocible; las líneas que no se interpretan se descartan y se informan en la vista previa.

### Trabajo restante
- Ninguno.

---

## 4. Dashboard de Patrimonio Neto

**Estado:** ✅ Implementado | **Prioridad:** Media

Implementado en `lib/screens/net_worth_screen.dart` con snapshots mensuales en Hive:

- `lib/models/net_worth_snapshot.dart` — `NetWorthSnapshot` (typeId 24) con `monthKey` `yyyy-MM`, `value` y `recordedAt`; `recordNetWorthSnapshot` actualiza el mes en curso en lugar de duplicarlo y conserva los últimos 120 registros en la caja `net_worth_snapshots`.
- Cálculo del patrimonio: saldos de las cuentas (`getTotalBalanceInMainCurrency`), inventario de todos los negocios a precio de venta (`BusinessProvider.allProducts`) y préstamos por cobrar (`Loan.remainingAmount`).
- Tarjeta principal con el total y la variación respecto al snapshot anterior, desglose por componente y botón "Guardar foto del mes".
- Gráfico de líneas con `fl_chart` y `CashChartCard` de los últimos 12 snapshots, con eje abreviado en k/M.
- Acceso desde Perfil → Funciones principales, con textos en español, inglés y francés.

### Nota contable
- Los préstamos se tratan como **cuentas por cobrar** (activo), no como pasivo: `remainingAmount` es lo que el prestatario aún debe. No se restan del patrimonio.

- Foto automática al abrir la app/pantalla: crea la foto del mes si falta y la actualiza el último día del mes (además del guardado manual).

### Trabajo restante
- Ninguno.

---

## 5. Programación de Tema Oscuro

**Estado:** ✅ Implementado | **Prioridad:** Media

Implementado en `AppProvider` y `SettingsScreen`:

- Ajustes "Programar modo oscuro", "Empieza a las" y "Termina a las" con `TimePicker`, visibles sólo cuando la programación está activa.
- `AppProvider` guarda `dark_mode_schedule_enabled`, `dark_mode_start_minutes` y `dark_mode_end_minutes` en `SharedPreferences` y revisa la franja cada minuto con un `Timer` (cancelado en `dispose`).
- `isWithinSchedule` (función pura) admite franjas que cruzan medianoche (19:00 → 07:00); inicio y fin iguales equivalen a todo el día.
- Elegir un tema manualmente desactiva la programación para no revertir la decisión del usuario.
- Textos en español, inglés y francés.

---

## 6. Escáner de Código de Barras para Productos

**Estado:** ✅ Implementado | **Prioridad:** Media

Implementado para el módulo de negocio:

- Pantalla `lib/screens/business/barcode_scanner_screen.dart`.
- Integración en el POS (`lib/screens/business/pos_screen.dart`) con escaneo continuo para agregar productos al carrito.
- Integración en `lib/screens/business/product_form_screen.dart`: botón de escaneo que rellena el SKU y evita la entrada manual.

### Trabajo restante
- Ninguno funcional. Opcional: validar compatibilidad con más formatos de código en dispositivos de gama baja.

---

## 7. Envío de Reportes por Correo

**Estado:** ✅ Implementado | **Prioridad:** Media

Implementado sobre la generación de PDF/Excel existente:

- `lib/services/report_email_service.dart` — `ReportEmailService.send` abre el compositor de correo con asunto y cuerpo (`mailto:`); si el dispositivo no tiene cliente de correo, entrega el archivo al selector nativo con `share_plus`.
- `lib/utils/export_email_helper.dart` — `sendReportByEmail` centraliza el flujo y muestra el resultado localizado (`email_opened`, `email_fallback_shared`, `email_not_available`).
- Acción "Enviar por correo" en:
  - Mi Cuenta → exportación PDF/Excel.
  - Cierres del negocio → PDF del cierre.
  - Reportes de préstamos → Excel.
  - Estadísticas → resumen de texto de la vista activa.
- Traducciones en español, inglés y francés (`export_email`, `export_email_sub`, `email_*`).

### Limitación conocida
- `mailto:` no admite adjuntos: el archivo se entrega al selector nativo, desde donde el usuario puede elegir su app de correo. La app nunca afirma que el correo se envió, solo que se abrió el compositor o el selector.

### Código existente
- `ExportService` — genera Excel y PDF.
- `WhatsAppShareService` — comparte texto y archivos por WhatsApp.
- `official_links.dart` — `LinkLauncher.email` usa `mailto:`.
- `share_plus` — ya incluido para compartir archivos.

---

## 8. Notificaciones de Presupuesto Excedido

**Estado:** ✅ Implementado | **Prioridad:** Alta

Implementado sobre los avisos inmediatos (SnackBar) que ya existían al registrar un gasto:

- `AppProvider._maybeNotifyBudgetExceeded` evalúa el gasto del mes tras `addTransaction` y `editTransaction`.
- Deduplicación por categoría y mes en `SharedPreferences` (`budget_alert_state`, JSON `{categoryId: "yyyy-M:nivel"}`) mediante `lib/services/budget_alert_state.dart`; solo se notifica al cruzar un nivel nuevo (80 % → 100 %).
- `NotificationService.showBudgetAlert` publica una notificación local persistente en el canal `budget_alerts`, con acción rápida "Ver gastos" y payload `budget:<categoryId>`.
- El toque abre `AllTransactionsScreen` filtrado por esa categoría (también en arranque en frío y tras desbloquear la app).
- Interruptor en `NotificationSettingsScreen` ligado a `setBudgetAlertsEnabled`; al desactivarlo se cancelan las alertas publicadas.
- Nombre de categoría localizado (ES/EN/FR) y textos `notif_budget_*` en los tres idiomas.

### Datos existentes
- `Category.monthlyBudget` — presupuesto de la categoría.
- `InternalTransaction` — transacciones del mes.
- `NotificationService` — servicio de notificaciones ya implementado.
- `NotificationSettingsScreen` — pantalla de configuración de notificaciones.

---

## Ya implementado fuera del roadmap

Funciones entregadas en versiones recientes que no estaban listadas originalmente:

- **Fotos de recibos** para gastos personales y de negocio (cámara/galería, vista previa, zoom y sincronización con Supabase Storage).
- **Historial de tasas de cambio** local (máximo 300 registros, con variación porcentual normalizada y acción de limpieza).
- **Envío de informes por WhatsApp** (resumen de texto y PDF) desde Estadísticas, Préstamos, Cierres del negocio y Mi Cuenta.
- **Respaldos cifrados controlados por el usuario** (AES-256-GCM + PBKDF2, formato `.crbak`, sin almacenar la contraseña).
- **Exportación de préstamos a CSV** desde el módulo de reportes.

---

## Mantenimiento técnico (pendiente)

- **Actualizar Android toolchain:** AGP 9.1.1 → ≥ 9.3.1 y Kotlin 2.4.10 → ≥ 2.4.20 (Flutter ya muestra advertencia). Requiere validar compatibilidad de plugins (`apklis_license_validator`, `artpay_lib`, `file_picker`, `home_widget`, `mobile_scanner`, `package_info_plus`, `share_plus`).
- **Migrar a Built-in Kotlin** cuando los plugins lo soporten (migración recomendada por Flutter; hoy el proyecto sigue en KGP).
- **Build release (R8/minify):** se observaron fallos intermitentes por estado de daemon de Gradle y crashes de JVM (`SIGSEGV` en R8) con Oracle JDK 25 y JBR 21 al compilar `--split-per-abi`. Workaround verificado: detener daemons (`cd android && ./gradlew --stop`) y compilar con un JDK 21 completo con `javac` (por ejemplo `/opt/android-studio/jbr`). Revisar al subir AGP/R8.

---

## Criterios para Priorización

| Característica | Estado | Esfuerzo | Impacto | Prioridad |
|----------------|:------:|:--------:|:-------:|:---------:|
| Metas de Ahorro | ✅ | Medio | Alto | Alta |
| Presupuestos vs Realidad | ✅ | Bajo | Alto | Alta |
| Importación CSV/OFX | ✅ | Alto | Alto | Alta |
| Notif. Presupuesto Excedido | ✅ | Bajo | Alto | Alta |
| Patrimonio Neto | ✅ | Medio | Medio | Media |
| Tema Oscuro Programado | ✅ | Bajo | Medio | Media |
| Escáner Código Barras | ✅ | Medio | Medio | Media |
| Envío Reportes por Correo | ✅ | Bajo | Medio | Media |

---

*Última actualización: 17 de diciembre de 2026*
