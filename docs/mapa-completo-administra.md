# Mapa completo de Administra: de RISEG ONE a la web

**15 de diciembre de 2026.** Lo pidió el dueño: *«debes tener bien claro todo para no andar
dejando todo de lado»*. Sale del router del escritorio (`lib/app/router/app_router.dart`) y de los
nueve inventarios de `seventra-backend/docs/inventario-riseg-one/`. El **orden** sigue viviendo en
[mudanza-a-la-nube.md](mudanza-a-la-nube.md); aquí está **qué cabe en cada menú y en qué etapa llega**.

**40 pestañas:** 18 hechas, 20 por hacer y 2 que no se mudan. Los nueve menús son los de
`lib/app/shell/apartados_web.dart`.

🚫 **Una etapa no se cierra** sin comparar sus renglones de aquí contra su inventario. Y antes de
dibujar una pantalla se mira en qué menú va.

🏷️ **Todo PDF lleva la identidad de la empresa que lo emite, nunca la de SEVENTRA.** Usa el logotipo
que se sube en Organización › Empresa y su nombre; si no subió logotipo, va su nombre solo, sin
logotipo de reemplazo. Administra es para cualquier empresa de servicios, así que tampoco se usan
los colores de RISEG ONE: los PDF que se traigan de allá (dispersión de nómina, resguardos,
reportes) se ajustan a esta regla al mudarse. Ya la cumplen el recibo de cobro y la ficha técnica.
Lo pidió el dueño el 18 de diciembre de 2026. **SEVENTRA sólo va al final, como publicidad:** un pie
pequeño «Hecho con SEVENTRA», nunca en el encabezado ni en lugar del logotipo de la empresa.

| Menú | Pestaña | Qué trae | Etapa |
|---|---|---|---|
| Dashboard | **Dashboard** | Cobertura por servicio, requiere atención, personal operativo, tiempos extra, próxima nómina, resultado financiero, cobranza y actividad reciente | 13 |
| Organización | **Empresa** | Expediente fiscal, logotipo, tarjeta fiscal (su PDF, en la 13) | ✅ hecha |
| Organización | **Sucursales** | Expediente, horario, tipos y ubicaciones | ✅ hecha |
| Organización | **Puestos** | Catálogo con niveles | ✅ hecha |
| Organización | **Áreas** | Catálogo y puestos de cada área | ✅ hecha |
| Comercial | **Clientes** | Expediente, contactos, razones sociales, portales, contratos y precios | ✅ hecha |
| Comercial | **Servicios** | Expediente, líneas, cobertura, avisos; cómo se cobra, en la 5 | ✅ hecha |
| Comercial | **Eventuales** | Evento, participantes, coberturas, costos y cobro | 12 |
| Finanzas | **Agenda** | Documentos por emitir; en RISEG One estaba en Comercial | ✅ hecha |
| Finanzas | **Cuentas por cobrar** | Vencimientos, atraso, reprogramar y cancelar | ✅ hecha |
| Finanzas | **Pagos** | Un pago repartido entre varias cuentas | ✅ hecha |
| Finanzas | **Complementos** | Pendientes y registrados | ✅ hecha |
| Finanzas | **Ingresos** | Los que vienen de un pago y los manuales | ✅ hecha |
| Finanzas | **Egresos** | Los manuales y los de tiempos extra (7C). Los que nacen en nómina, compras, vehículos, telefonía, préstamos, eventuales y deudas llegan con cada módulo | ✅ hecha |
| Finanzas | **Categorías** | Las que clasifican ingresos y egresos | ✅ hecha |
| Finanzas | **Deudas y crédito** | Deudas, tarjetas de crédito y sus pagos. Los intereses se anotan al pagar; a la tarjeta se le agregan intereses y comisiones. Un préstamo nuevo dice a qué cuenta entró el dinero, sin contarlo como ingreso. Un egreso se puede pagar con tarjeta | ✅ hecha |
| Finanzas | **Bancos y efectivo** (las cuentas financieras de RISEG One) | Saldos y transferencias. Los bancos son los de Organización › Cuentas bancarias, sin capturarlos otra vez; se suma el efectivo | ✅ hecha |
| Finanzas | **Planeación** | Cuánto vas a tener en 30, 60 o 90 días, día por día y semana por semana; lo atrasado aparte, con su promesa o su pago. Sólo cuenta lo que ya existe; la nómina se suma cuando llegue Personal | ✅ hecha |
| Finanzas | **Resumen** | Cuánto tienes, te deben y debes; los próximos 30 días; avisos de negativo y de atrasos; cómo te fue en el mes. Es lo primero al entrar a Finanzas | ✅ hecha |
| Personal | **Empleados** | ✅ **Consultar (6):** quién trabaja hoy y dónde, filtros por puesto, turno, asignación y plantilla, y el expediente completo (datos, domicilio, historial, dónde trabaja y sueldo, evaluaciones, documentos, banco con permiso y ficha técnica para abrir). ✅ **Alta y expediente (7A):** dar de alta en tres pasos (con la posición del servicio y su sueldo de referencia), foto, documentos, evaluaciones, domicilio, banco y corregir datos, cada uno con su permiso. ✅ **Mover (7B):** cambiar de servicio (sin permiso de sueldos conserva el que tiene), retirar del servicio, sueldo y bono (también a futuro, y anular uno mal capturado), posiciones sin cubrir, baja, reingreso y la ficha técnica en PDF con folio. ✅ **Tiempos extra (7C):** en su propia pestaña, y en el expediente las faltas cubiertas | 6 ✅, 7A ✅, 7B ✅ y 7C ✅ |
| Personal | **Bajas** | Quién se fue en el periodo, por qué, cuánto duró, de qué servicio y cada mes; aviso si se van pronto. Sólo se consulta: la baja se da en Empleados (7) | ✅ hecha |
| Personal | **Tiempos extra** | Cubrir ausencias, vacantes u otro motivo, con personal propio o de fuera; el servicio siempre se elige a mano. El pago y cada costo adicional (traslado, transporte, recarga…) salen como egresos o cargos a tarjeta en Finanzas, que sólo se corrigen o cancelan desde el tiempo extra. La falta queda en el expediente de quien faltó, para la nómina | ✅ hecha (7C, 18-dic-2026) |
| Personal | **Nómina** | Generar, revisar, faltas, bono, cerrar, pagar y PDF de dispersión | 8 |
| Personal | **Descuentos** | Préstamos, botas y resguardos, con sus cuotas | 8 |
| Compras e inventario | **Compras** | Registrar, corregir, cancelar y comprobante | 10 |
| Compras e inventario | **Artículos** | Tallas, unidades con serie, entradas, bajas, ajustes, entregas con resguardo firmado, lavandería y reparación | 10 |
| Compras e inventario | **Reportes de inventario** | Existencias, entregas y costos | 10 |
| Activos | **Flotilla** | Expediente, asignación, kilometraje, documentos y mantenimiento | 9 |
| Activos | **Alertas de vehículos** | Verificación, tenencia y mantenimiento por vencer | 9 |
| Activos | **Equipos telefónicos** | Equipos y a quién están asignados | 9 |
| Activos | **Líneas telefónicas** | Líneas, recargas y responsable | 9 |
| Reportes | **General** | Resumen del periodo | 13 |
| Reportes | **Finanzas** | Ingresos, egresos por origen y categoría | 13 |
| Reportes | **Personal y nómina** | Plantilla, rotación y nómina | 13 |
| Reportes | **Operación** | Compras, inventario, vehículos y telefonía | 13 |
| Reportes | **Patrimonio y bajas** | Qué pasó con cada bien al dar de baja a alguien, y su descuento | 13 |
| Configuración | **Usuarios** | Invitar, permisos, quitar acceso y reasignar | ✅ hecha |
| Configuración | **Auditoría** | Quién hizo qué y cuándo | ✅ hecha |
| — | **Respaldo** | En la nube respalda Google | No se muda |
| — | **Bóveda** | Se rediseña después de la primera versión | No se muda |

En todos los menús: **búsqueda** (etapa 13) y **campana**, donde cada módulo añade su grupo en su
propia etapa: documentos por emitir, cuentas por cobrar, pagos y complementos en la 5; verificación
y tenencia de vehículos en la 9.

## Lo que el plan no nombraba

| Qué | Por qué faltaba y cómo queda | Dónde |
|---|---|---|
| **Ingresos manuales, categorías, deudas y tarjetas, transferencias entre cuentas, planeación y resumen** | El plan sólo decía «egresos y cuentas» | Etapa 11 |
| **Bienes pendientes al dar de baja a alguien** | Personal se construye antes que Activos e Inventario. La baja hará la parte laboral y avisará; al llegar esos módulos **se regresa a la pantalla de baja** para que bloquee con bienes sin devolver, como RISEG One | Etapas 9 y 10 |
| **El egreso de tiempos extra, nómina, préstamos, vehículos, telefonía y compras** | Finanzas (11) se adelantó a Personal (6) el 16-dic-2026, por decisión del dueño: cada módulo crea su egreso directamente, **sin volver a capturarlo**. Planeación y Resumen empiezan con lo que exista, y cada módulo **regresa** a sumarles lo suyo | Etapas 7 a 10 y 12 |
| **Finiquito y recibo de nómina por empleado** | **RISEG ONE no tiene ninguno de los dos.** Lo que allá se llama «conciliación de baja» es la devolución de bienes, no dinero, y el único PDF de nómina es el de dispersión (inventario 06 §5.14). Documentos anteriores los daban por existentes. Si se quieren, son funciones nuevas: lo decide el dueño al empezar Nómina | Etapa 8, por decidir |
