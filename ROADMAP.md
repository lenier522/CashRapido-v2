# Roadmap - CashRapido

Mejoras y nuevas funcionalidades propuestas para futuras versiones.

**Leyenda:** ✅ Implementado · 🟡 Parcial · ⏳ Pendiente

---

## Resumen de estado

| # | Funcionalidad | Estado | Prioridad |
|---|---------------|:------:|:---------:|
| 1 | Metas de Ahorro | ⏳ Pendiente | Alta |
| 2 | Presupuestos vs Realidad | ✅ Implementado | Alta |
| 3 | Importación de Estados de Cuenta (CSV/OFX) | ⏳ Pendiente | Alta |
| 4 | Dashboard de Patrimonio Neto | ⏳ Pendiente | Media |
| 5 | Programación de Tema Oscuro | ⏳ Pendiente | Media |
| 6 | Escáner de Código de Barras para Productos | ✅ Implementado | Media |
| 7 | Envío de Reportes por Correo | ✅ Implementado | Media |
| 8 | Notificaciones de Presupuesto Excedido | ✅ Implementado | Alta |

---

## 1. Metas de Ahorro

**Estado:** ⏳ Pendiente | **Prioridad:** Alta

Actualmente existe un `StreakCalendarScreen` que registra la racha de inicios de sesión y las cuentas de tipo ahorro (`AccountTypes.savings`) con rendimiento, pero no hay un sistema de metas de ahorro con objetivo y progreso.

### Implementación sugerida

- Nueva pantalla `savings_goals_screen.dart` en `lib/screens/`.
- Nuevo modelo `SavingGoal` con Hive adapter: `id`, `name`, `targetAmount`, `currentAmount`, `currency`, `deadline`, `createdAt`, `color`.
- Nuevo provider o extender `AppProvider` con métodos CRUD para metas.
- Barra de progreso visual (circular o lineal) con porcentaje cumplido.
- Sugerencias automáticas: basado en el promedio de gastos mensuales, calcular cuánto podría ahorrar el usuario por mes y estimar fecha de cumplimiento.
- Notificación al alcanzar el 50%, 75% y 100% de la meta.

### Dependencias
- Ninguna nueva. Usar `fl_chart` (ya incluido) para gráficos de progreso.

---

## 2. Presupuestos vs Realidad

**Estado:** ✅ Implementado | **Prioridad:** Alta

Implementado dentro de `lib/screens/stats_screen.dart`:

- Gráfica mensual de presupuestos con `_buildBudgetChart` (máximo 6 categorías visibles).
- Comparación por categoría: presupuesto, gastado, restante/excedido y porcentaje usado.
- Barra de progreso con color dinámico mediante `_buildBudgetProgress` y `CashProgressBar`.
- Edición rápida del presupuesto desde la misma pantalla con `_showEditBudgetDialog`.
- Validación y avisos al registrar gastos que superan el 80% o el 100% del presupuesto en `lib/widgets/add_transaction_modal.dart`.

### Trabajo restante
- Ninguno funcional. La alerta persistente por notificación local está cubierta en el punto 8.

---

## 3. Importación de Estados de Cuenta (CSV/OFX)

**Estado:** ⏳ Pendiente | **Prioridad:** Alta

Permitir a los usuarios importar extractos bancarios en formato CSV o OFX para evitar el registro manual de transacciones.

### Implementación sugerida

- Nueva pantalla `import_screen.dart` con selector de archivo (usar `file_picker` ya incluido).
- Servicio `import_service.dart` con parseadores para CSV y OFX.
- Mapeo de columnas configurable por el usuario (ej: "columna A = fecha, columna B = monto, columna C = descripción").
- Categorización automática por palabras clave en la descripción (ej: "NETFLIX" → categoría "Entretenimiento").
- Vista previa de transacciones detectadas antes de importar.
- Detección de duplicados para evitar transacciones repetidas.

### Datos existentes
- `file_picker` ya está incluido.
- `ExportService.exportLoansToCSV` solo exporta préstamos; no existe parseador de importación.

---

## 4. Dashboard de Patrimonio Neto

**Estado:** ⏳ Pendiente | **Prioridad:** Media

Pantalla que muestre la evolución del patrimonio neto del usuario en el tiempo: (Activos - Pasivos).

### Implementación sugerida

- Nueva sección en `StatsScreen` o pantalla dedicada `net_worth_screen.dart`.
- **Activos:** Suma de saldos de todas las tarjetas (`AccountCard.balance`), valor del inventario de productos (`Product.salePrice × Product.currentStock`), efectivo.
- **Pasivos:** Saldo pendiente de préstamos (`Loan.remainingAmount`).
- **Patrimonio Neto:** Activos - Pasivos.
- Gráfico de líneas con `fl_chart` mostrando la evolución mensual.
- Snapshot mensual automático (guardar fecha + valor del patrimonio cada mes en Hive).

### Datos existentes
- `AccountCard.balance` — saldo de tarjetas.
- `Loan.remainingAmount` — deuda pendiente.
- `Product` — valor del inventario.

---

## 5. Programación de Tema Oscuro

**Estado:** ⏳ Pendiente | **Prioridad:** Media

Permitir que el dark mode se active y desactive automáticamente a horas configurables por el usuario.

Actualmente `SettingsScreen` solo ofrece el interruptor manual de modo oscuro y `AppProvider.themeMode` guarda la preferencia.

### Implementación sugerida

- Nuevas opciones en `SettingsScreen`:
  - "Activar modo oscuro automáticamente" (toggle).
  - "Hora de inicio" (TimePicker).
  - "Hora de fin" (TimePicker).
- En `AppProvider`, agregar un `Timer` periódico (cada minuto) que verifique la hora actual y cambie `themeMode` automáticamente.
- Si el usuario establece un horario manual, desactivar la programación automática.

### Código existente
- `AppProvider.themeMode` y `setThemeMode` ya controlan el tema. Solo falta la lógica de temporizador y su persistencia.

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

## Criterios para Priorización

| Característica | Estado | Esfuerzo | Impacto | Prioridad |
|----------------|:------:|:--------:|:-------:|:---------:|
| Metas de Ahorro | ⏳ | Medio | Alto | Alta |
| Presupuestos vs Realidad | ✅ | Bajo | Alto | Alta |
| Importación CSV/OFX | ⏳ | Alto | Alto | Alta |
| Notif. Presupuesto Excedido | ✅ | Bajo | Alto | Alta |
| Patrimonio Neto | ⏳ | Medio | Medio | Media |
| Tema Oscuro Programado | ⏳ | Bajo | Medio | Media |
| Escáner Código Barras | ✅ | Medio | Medio | Media |
| Envío Reportes por Correo | ✅ | Bajo | Medio | Media |

---

*Última actualización: Diciembre 2026*
