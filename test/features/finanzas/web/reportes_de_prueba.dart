// Los reportes de ejemplo, con la forma exacta de `reports/collections`: los de las imágenes
// aprobadas de F7.
Map<String, dynamic> _monto(int cuantas, int menores, {String? promesa}) => {
  'count': cuantas,
  'amountMinor': menores,
  'promisedOn': promesa,
};

Map<String, dynamic> _renglon(
  String id,
  String cliente,
  String servicio,
  String folio,
  String vence, {
  bool deAntes = false,
  int cargo = 0,
  int anterior = 0,
  int pagado = 0,
  String estado = 'pagada',
  bool parcial = false,
  int atraso = 0,
}) => {
  'receivableId': id,
  'clientId': 'c-$id',
  'clientName': cliente,
  'services': [servicio],
  'folio': folio,
  'dueOn': vence,
  'fromBefore': deAntes,
  'chargeMinor': cargo,
  'previousMinor': anterior,
  'paidMinor': pagado,
  'balanceMinor': cargo + anterior - pagado,
  'state': estado,
  'partiallyPaid': parcial,
  'daysLate': atraso,
};

Map<String, dynamic> cobranzaEnJson({
  String moneda = 'MXN',
  int porEmitir = 1,
  List<Map<String, dynamic>>? renglones,
}) => {
  'currency': moneda,
  'chargesMinor': 14473000,
  'previousMinor': 3480000,
  'totalMinor': 17953000,
  'paidMinor': 11196000,
  'balanceMinor': 6757000,
  'paidPercent': 62.4,
  'clientsOwing': 2,
  'toIssue': _monto(porEmitir, porEmitir * 2784000),
  'rows':
      renglones ??
      [
        _renglon(
          'x1',
          'Residencial Los Encinos',
          'Acceso principal',
          'A-1042',
          '2027-01-20',
          cargo: 3393000,
          estado: 'vencida',
          atraso: 8,
        ),
        _renglon(
          'x2',
          'Plaza Norte',
          'Vigilancia',
          'A-1043',
          '2027-02-05',
          cargo: 5900000,
          pagado: 3000000,
          estado: 'por_vencer',
          parcial: true,
        ),
        _renglon(
          'x3',
          'Hospital San Ángel',
          'Urgencias',
          'A-1044',
          '2027-01-25',
          cargo: 5180000,
          pagado: 5180000,
        ),
        _renglon(
          'x4',
          'Residencial Los Encinos',
          'Acceso principal',
          'A-1019',
          '2026-12-20',
          deAntes: true,
          anterior: 3480000,
          pagado: 3016000,
          estado: 'vencida',
          parcial: true,
          atraso: 39,
        ),
      ],
};

Map<String, dynamic> delMesEnJson({
  String corte = '2027-01-28',
  int sinTotal = 0,
  List<Map<String, dynamic>>? monedas,
}) => {
  'month': '2027-01-01',
  'cutoff': corte,
  'toIssueWithoutTotal': sinTotal,
  'currencies': monedas ?? [cobranzaEnJson()],
};

Map<String, dynamic> carteraAHoyEnJson({bool vacia = false}) => {
  'today': '2027-01-28',
  'currencies': [
    {
      'aging': {
        'currency': 'MXN',
        'total': vacia ? _monto(0, 0) : _monto(3, 6757000),
        'overdue': vacia ? _monto(0, 0) : _monto(2, 3857000),
        'dueSoon': _monto(0, 0),
        'later': vacia ? _monto(0, 0) : _monto(1, 2900000),
        'current': vacia ? _monto(0, 0) : _monto(1, 2900000),
        'days1To30': vacia ? _monto(0, 0) : _monto(1, 3393000),
        'days31To60': vacia ? _monto(0, 0) : _monto(1, 464000),
        'days61To90': _monto(0, 0),
        'over90': _monto(0, 0),
      },
      'overduePercent': vacia ? null : 57.1,
      'averageDaysLate': vacia ? null : 11,
      'expected': {
        'within7': vacia ? _monto(0, 0) : _monto(1, 3393000, promesa: '2027-02-04'),
        'days8To15': vacia ? _monto(0, 0) : _monto(1, 2900000),
        'days16To30': _monto(0, 0),
        'later': _monto(0, 0),
        'withoutDate': vacia ? _monto(0, 0) : _monto(1, 464000),
      },
      'clients': vacia
          ? <Object>[]
          : [
              {
                'clientId': 'c1',
                'clientName': 'Residencial Los Encinos',
                'count': 2,
                'overdueMinor': 3857000,
                'balanceMinor': 3857000,
                'folio': 'A-1019',
                'dueOn': '2026-12-20',
                'daysLate': 39,
              },
              {
                'clientId': 'c2',
                'clientName': 'Plaza Norte',
                'count': 1,
                'overdueMinor': 0,
                'balanceMinor': 2900000,
                'folio': 'A-1043',
                'dueOn': '2027-02-05',
                'daysLate': 0,
              },
            ],
    },
  ],
};
