import 'package:app_core/app_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Something the person can fix, in words they can act on.
class TenancyFailure implements Exception {
  const TenancyFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// One product and the stock on hand across every outlet.
class StockOnHand {
  const StockOnHand({required this.product, required this.qty});

  final Product product;
  final double qty;
}

/// Everything the dashboard needs, in one read.
///
/// Each period carries its own summary and its own series so the dashboard's
/// dropdown and chart filters answer immediately from memory instead of going
/// back to the network for every tap.
class DashboardData {
  const DashboardData({
    required this.today,
    required this.week,
    required this.month,
    required this.todaySeries,
    required this.weekSeries,
    required this.monthSeries,
    required this.salesActivity,
  });

  final BusinessSummary today;
  final BusinessSummary week;
  final BusinessSummary month;
  final List<SalesPoint> todaySeries;
  final List<SalesPoint> weekSeries;
  final List<SalesPoint> monthSeries;
  final List<SaleActivity> salesActivity;
}

/// Every Supabase call that is not authentication.
///
/// Screens never build a Postgrest query. Each method either returns a domain
/// object or a [TenancyFailure] whose message a person can act on.
class TenancyRepository {
  TenancyRepository(SupabaseClient client) : _connection = client;

  /// A stand-in that owns its own rows, for the local preview build.
  ///
  /// Nothing here opens a socket. A subclass overrides the calls it answers;
  /// anything it forgets fails loudly instead of reaching for a connection
  /// that does not exist.
  TenancyRepository.memory() : _connection = null;

  final SupabaseClient? _connection;

  SupabaseClient get _client => _connection!;

  // --- reads -----------------------------------------------------------------

  Future<List<Outlet>> outlets(String businessId) => _guard(() async {
    final List<Map<String, dynamic>> rows = await _client
        .from('outlets')
        .select('id, business_id, name, address, active')
        .eq('business_id', businessId)
        .order('name');
    return rows.map(_outlet).toList();
  });

  Future<List<Member>> team(String businessId) => _guard(() async {
    final List<Map<String, dynamic>> rows = await _client
        .from('memberships')
        .select('id, user_id, role, active, created_at')
        .eq('business_id', businessId)
        .order('created_at');

    final List<String> userIds = rows
        .map((Map<String, dynamic> row) => row['user_id'] as String)
        .toList();
    final Map<String, String> names = <String, String>{};
    if (userIds.isNotEmpty) {
      final List<Map<String, dynamic>> profiles = await _client
          .from('profiles')
          .select('id, full_name')
          .inFilter('id', userIds);
      for (final Map<String, dynamic> profile in profiles) {
        names[profile['id'] as String] = profile['full_name'] as String;
      }
    }

    return rows.map((Map<String, dynamic> row) {
      final String userId = row['user_id'] as String;
      return Member(
        membershipId: row['id'] as String,
        userId: userId,
        fullName: names[userId] ?? 'Someone',
        role: BusinessRole.parse(row['role']),
        active: row['active'] as bool,
        joinedAt: _date(row['created_at']),
      );
    }).toList();
  });

  Future<List<Product>> products(String businessId) => _guard(() async {
    final List<Map<String, dynamic>> rows = await _client
        .from('products')
        .select(
          'id, business_id, barcode, name, category, unit, '
          'cost_paise, price_paise, reorder_point, active, created_at, '
          'pricing_method, mrp_paise, gst_percentage, margin_percentage, '
          'selling_discount_percentage, purchasing_discount_percentage',
        )
        .eq('business_id', businessId)
        .order('name');
    return rows.map(_product).toList();
  });

  /// The ledger behind one product's stock, newest first.
  ///
  /// Stock on hand is the sum of these rows. Showing them is what lets a person
  /// check a count instead of trusting a number that appeared by itself.
  Future<List<StockMovement>> stockMovements(String productId) =>
      _guard(() async {
        final List<Map<String, dynamic>> rows = await _client
            .from('stock_movements')
            .select('id, product_id, outlet_id, kind, qty, note, created_at')
            .eq('product_id', productId)
            .order('created_at', ascending: false)
            .limit(50);
        return rows
            .map(
              (Map<String, dynamic> row) => StockMovement(
                id: row['id'] as String,
                productId: row['product_id'] as String,
                outletId: row['outlet_id'] as String,
                kind: row['kind'] as String,
                qty: _decimal(row['qty']),
                note: row['note'] as String?,
                createdAt: _date(row['created_at']),
              ),
            )
            .toList();
      });

  Future<List<StockLevel>> stockLevels(String businessId) => _guard(() async {
    final List<Map<String, dynamic>> rows = await _client
        .from('product_stock')
        .select('product_id, outlet_id, qty_on_hand')
        .eq('business_id', businessId)
        // The view is a left join, so a product that has never moved comes back
        // once with `outlet_id = null` and a zero. There is no such outlet:
        // zero stock is the absence of a row, which every caller already reads
        // as nothing on hand.
        .not('outlet_id', 'is', null);
    return rows
        .map(
          (Map<String, dynamic> row) => StockLevel(
            productId: row['product_id'] as String,
            outletId: row['outlet_id'] as String,
            qty: _decimal(row['qty_on_hand']),
          ),
        )
        .toList();
  });

  /// The products that have ever moved at an outlet, which is the evidence a
  /// label sheet needs. A sold-out product still appears here; a catalogue
  /// entry that was never received does not.
  ///
  /// [outletId] null means every outlet in the business on one sheet.
  Future<Set<String>> stockedProductIds({
    required String businessId,
    String? outletId,
  }) => _guard(() async {
    var query = _client
        .from('product_stock')
        .select('product_id')
        .eq('business_id', businessId)
        .not('last_movement_at', 'is', null);
    if (outletId != null) query = query.eq('outlet_id', outletId);
    final List<Map<String, dynamic>> rows = await query;
    return <String>{
      for (final Map<String, dynamic> row in rows) row['product_id'] as String,
    };
  });

  /// Every movement in a window, with the names the ledger shows.
  ///
  /// One query, capped at 300 rows: the ledger is read a period at a time, not
  /// downloaded whole. The person comes back null for an employee because the
  /// database only lets an owner read a colleague's profile; the screen shows a
  /// dash rather than a name the reader is not entitled to.
  Future<List<StockLedgerEntry>> stockLedger({
    required String businessId,
    required DateTime since,
    required DateTime until,
  }) => _guard(() async {
    final List<Map<String, dynamic>> rows = await _client
        .from('stock_movements')
        .select(
          'id, kind, qty, note, created_at, outlet_id, '
          'products(name, unit), outlets(name), profiles(full_name)',
        )
        .eq('business_id', businessId)
        .gte('created_at', since.toUtc().toIso8601String())
        .lt('created_at', until.toUtc().toIso8601String())
        .order('created_at', ascending: false)
        .limit(300);

    return rows.map((Map<String, dynamic> row) {
      final Map<String, dynamic>? product = _embed(row['products']);
      final Map<String, dynamic>? outlet = _embed(row['outlets']);
      final Map<String, dynamic>? actor = _embed(row['profiles']);
      return StockLedgerEntry(
        id: row['id'] as String,
        productName: product?['name'] as String? ?? 'Removed product',
        unit: product?['unit'] as String? ?? '',
        outletId: row['outlet_id'] as String,
        outletName: outlet?['name'] as String? ?? 'Unknown outlet',
        kind: row['kind'] as String,
        qty: _decimal(row['qty']),
        note: row['note'] as String?,
        actorName: actor?['full_name'] as String?,
        createdAt: _date(row['created_at']),
      );
    }).toList();
  });

  Future<List<JoinRequest>> joinRequests(String businessId) => _guard(() async {
    final List<Map<String, dynamic>> rows = await _client
        .from('join_requests')
        .select(
          'id, business_id, user_id, member_name, role, status, '
          'requested_at, note',
        )
        .eq('business_id', businessId)
        .eq('status', 'pending')
        .order('requested_at');
    return rows.map(_joinRequest).toList();
  });

  /// The caller's own requests, readable before they are a member.
  Future<List<JoinRequest>> myJoinRequests() => _guard(() async {
    final Object? raw = await _client.rpc('my_join_requests');
    return _rows(raw).map((Map<String, dynamic> row) {
      return JoinRequest(
        id: row['request_id'] as String,
        businessId: row['business_id'] as String,
        businessName: row['business_name'] as String? ?? '',
        userId: '',
        memberName: '',
        role: BusinessRole.parse(row['role']),
        status: RequestStatus.parse(row['status']),
        requestedAt: _date(row['requested_at']),
        note: row['note'] as String?,
      );
    }).toList();
  });

  Future<List<ChangeRequest>> changeRequests(
    String businessId, {
    String? requestedBy,
  }) => _guard(() async {
    var query = _client
        .from('change_requests')
        .select(
          'id, business_id, product_id, kind, payload, requested_by, '
          'status, requested_at, note',
        )
        .eq('business_id', businessId);
    query = requestedBy != null
        ? query.eq('requested_by', requestedBy)
        : query.eq('status', 'pending');
    final List<Map<String, dynamic>> rows = await query.order('requested_at');

    final Set<String> userIds = rows
        .map((Map<String, dynamic> row) => row['requested_by'] as String)
        .toSet();
    final Map<String, String> names = <String, String>{};
    if (userIds.isNotEmpty) {
      final List<Map<String, dynamic>> profiles = await _client
          .from('profiles')
          .select('id, full_name')
          .inFilter('id', userIds.toList());
      for (final Map<String, dynamic> profile in profiles) {
        names[profile['id'] as String] = profile['full_name'] as String;
      }
    }

    return rows.map((Map<String, dynamic> row) {
      final String requester = row['requested_by'] as String;
      return ChangeRequest(
        id: row['id'] as String,
        businessId: row['business_id'] as String,
        productId: row['product_id'] as String?,
        kind: ChangeKind.parse(row['kind']),
        payload: _map(row['payload']),
        requestedBy: requester,
        requesterName: names[requester],
        status: RequestStatus.parse(row['status']),
        requestedAt: _date(row['requested_at']),
        note: row['note'] as String?,
      );
    }).toList();
  });

  Future<List<BusinessKey>> businessKeys(String businessId) => _guard(() async {
    final List<Map<String, dynamic>> rows = await _client
        .from('business_keys')
        .select('id, code, role, created_at, expires_at, revoked_at, used_at')
        .eq('business_id', businessId)
        .isFilter('used_at', null)
        .isFilter('revoked_at', null)
        .order('created_at', ascending: false);
    return rows
        .map(
          (Map<String, dynamic> row) => BusinessKey(
            id: row['id'] as String,
            code: row['code'] as String,
            role: BusinessRole.parse(row['role']),
            createdAt: _date(row['created_at']),
            expiresAt: _date(row['expires_at']),
            revoked: row['revoked_at'] != null,
          ),
        )
        .toList();
  });

  Future<List<LeaveRequest>> leaveRequests(String businessId) =>
      _guard(() async {
        final List<Map<String, dynamic>> rows = await _client
            .from('leave_requests')
            .select('id, business_id, user_id, status, requested_at')
            .eq('business_id', businessId)
            .order('requested_at', ascending: false);
        return rows
            .map(
              (Map<String, dynamic> row) => LeaveRequest(
                id: row['id'] as String,
                businessId: row['business_id'] as String,
                businessName: '',
                userId: row['user_id'] as String,
                memberName: '',
                status: RequestStatus.parse(row['status']),
                requestedAt: _date(row['requested_at']),
              ),
            )
            .toList();
      });

  Future<DashboardData> dashboard({
    required String businessId,
    required BusinessRole role,
  }) => _guard(() async {
    final DateTime now = DateTime.now();
    final DateTime todayStart = DateTime(now.year, now.month, now.day);
    final DateTime weekStart = todayStart.subtract(const Duration(days: 6));
    final DateTime monthStart = DateTime(now.year, now.month);
    final DateTime until = now.add(const Duration(seconds: 1));

    Map<String, Object?> summaryParams(DateTime since) => <String, Object?>{
      'p_business': businessId,
      'p_since': since.toUtc().toIso8601String(),
      'p_until': until.toUtc().toIso8601String(),
    };

    Map<String, Object?> seriesParams(DateTime since, String bucket) =>
        <String, Object?>{
          'p_business': businessId,
          'p_since': since.toUtc().toIso8601String(),
          'p_until': until.toUtc().toIso8601String(),
          'p_bucket': bucket,
        };

    final List<Object?> results = await Future.wait(<Future<Object?>>[
      _client.rpc('business_summary', params: summaryParams(todayStart)),
      _client.rpc('business_summary', params: summaryParams(weekStart)),
      _client.rpc('business_summary', params: summaryParams(monthStart)),
      _client.rpc('sales_series', params: seriesParams(todayStart, 'hour')),
      _client.rpc('sales_series', params: seriesParams(weekStart, 'day')),
      _client.rpc('sales_series', params: seriesParams(monthStart, 'day')),
      _client.rpc(
        'recent_sales',
        params: <String, Object?>{'p_business': businessId, 'p_limit': 8},
      ),
    ]);

    List<SalesPoint> series(Object? raw) => _rows(raw)
        .map(
          (Map<String, dynamic> row) => SalesPoint(
            at: _date(row['bucket_start']),
            revenuePaise: _int(row['revenue_paise']),
            saleCount: _int(row['sale_count']),
          ),
        )
        .toList();

    return DashboardData(
      today: _summary(_first(results[0])),
      week: _summary(_first(results[1])),
      month: _summary(_first(results[2])),
      todaySeries: series(results[3]),
      weekSeries: series(results[4]),
      monthSeries: series(results[5]),
      salesActivity: _rows(results[6]).map((Map<String, dynamic> row) {
        final bool cancelledEvent = row['event_kind'] == 'cancelled';
        final Object? rawStatus = row['payment_status'];
        return SaleActivity(
          saleId: row['sale_id'] as String,
          at: _date(row['occurred_at']),
          actorName: row['actor_name'] as String? ?? 'Unknown',
          sellerName: row['seller_name'] as String?,
          outletName: row['outlet_name'] as String? ?? 'Unknown outlet',
          totalPaise: _int(row['total_paise']),
          items: _decimal(row['items']),
          productNames: _textList(row['item_names']),
          kind: cancelledEvent
              ? SaleActivityKind.cancellation
              : SaleActivityKind.sale,
          billNo: row['bill_no'] as String?,
          customerName: row['customer_name'] as String?,
          paymentStatus: rawStatus == null
              ? (cancelledEvent
                    ? BillPaymentStatus.cancelled
                    : BillPaymentStatus.paid)
              : BillPaymentStatus.parse(rawStatus),
          outstandingPaise: _int(row['outstanding_paise']),
        );
      }).toList(),
    );
  });

  Future<List<OutletSnapshot>> outletComparison({
    required String businessId,
    required DateTime since,
    required DateTime until,
    int topItems = 5,
  }) => _guard(() async {
    final Object? raw = await _client.rpc(
      'outlet_comparison',
      params: <String, Object?>{
        'p_business': businessId,
        'p_since': since.toUtc().toIso8601String(),
        'p_until': until.toUtc().toIso8601String(),
      },
    );
    final List<OutletSnapshot> rows = _rows(raw).map(_outletSnapshot).toList();

    final List<OutletSnapshot> withItems = <OutletSnapshot>[];
    for (final OutletSnapshot outlet in rows) {
      final Object? topRaw = await _client.rpc(
        'outlet_top_items',
        params: <String, Object?>{
          'p_business': businessId,
          'p_since': since.toUtc().toIso8601String(),
          'p_until': until.toUtc().toIso8601String(),
          'p_limit': topItems,
        },
      );
      final List<SoldItem> sold = _rows(topRaw)
          .where(
            (Map<String, dynamic> row) => row['outlet_id'] == outlet.outletId,
          )
          .map(
            (Map<String, dynamic> row) => SoldItem(
              productId: row['product_id'] as String,
              name: row['product_name'] as String,
              qty: _decimal(row['qty']),
              revenuePaise: _int(row['revenue_paise']),
            ),
          )
          .toList();
      withItems.add(
        OutletSnapshot(
          outletId: outlet.outletId,
          name: outlet.name,
          revenuePaise: outlet.revenuePaise,
          saleCount: outlet.saleCount,
          itemsSold: outlet.itemsSold,
          cogsPaise: outlet.cogsPaise,
          stockValuePaise: outlet.stockValuePaise,
          lowStockCount: outlet.lowStockCount,
          topItems: sold,
        ),
      );
    }
    return withItems;
  });

  /// When each product last sold, anywhere in the business.
  ///
  /// Products that never sold are absent rather than dated, which is the
  /// distinction the dead-stock rule needs.
  Future<Map<String, DateTime>> lastSold(String businessId) => _guard(() async {
    final Object? raw = await _client.rpc(
      'product_last_sale',
      params: <String, Object?>{'p_business': businessId},
    );
    return <String, DateTime>{
      for (final Map<String, dynamic> row in _rows(raw))
        row['product_id'] as String: _date(row['last_sold_at']),
    };
  });

  /// Four movement totals per outlet for a period.
  Future<List<OutletMovement>> movementSummary({
    required String businessId,
    required DateTime since,
    required DateTime until,
  }) => _guard(() async {
    final Object? raw = await _client.rpc(
      'movement_summary',
      params: <String, Object?>{
        'p_business': businessId,
        'p_since': since.toUtc().toIso8601String(),
        'p_until': until.toUtc().toIso8601String(),
      },
    );
    return _rows(raw)
        .map(
          (Map<String, dynamic> row) => OutletMovement(
            outletId: row['outlet_id'] as String,
            outletName: row['outlet_name'] as String,
            inQty: _decimal(row['in_qty']),
            outQty: _decimal(row['out_qty']),
            soldQty: _decimal(row['sold_qty']),
            damagedQty: _decimal(row['damaged_qty']),
          ),
        )
        .toList();
  });

  Future<List<ActivityEvent>> activity(String businessId) => _guard(() async {
    final Object? raw = await _client.rpc(
      'business_activity',
      params: <String, Object?>{'p_business': businessId, 'p_limit': 80},
    );
    return _rows(raw).map(_activity).toList();
  });

  Future<List<Map<String, dynamic>>> mySales(String businessId) =>
      _guard(() async {
        return await _client
            .from('sales')
            .select('id, outlet_id, total_paise, payment_method, sold_at')
            .eq('business_id', businessId)
            .order('sold_at', ascending: false)
            .limit(25);
      });

  /// The bill history for a window, newest first.
  ///
  /// The database decides who may see what: an owner reads every sale in the
  /// business, an employee only their own. The screen does not filter by person
  /// and cannot widen the query, so the policy is the only rule.
  Future<List<BillSummary>> billHistory({
    required String businessId,
    required DateTime since,
    required DateTime until,
    int limit = 100,
  }) => _guard(() async {
    final List<Map<String, dynamic>> rows = await _client
        .from('sales')
        .select(
          'id, total_paise, payment_method, sold_at, cancelled_at, '
          'bill_no, customer_name, outlets(name), sale_items(qty)',
        )
        .eq('business_id', businessId)
        .gte('sold_at', since.toUtc().toIso8601String())
        .lt('sold_at', until.toUtc().toIso8601String())
        .order('sold_at', ascending: false)
        .limit(limit);

    final Map<String, Map<String, dynamic>> balances = await _saleBalances(
      rows.map((Map<String, dynamic> row) => row['id'] as String),
    );

    return rows.map((Map<String, dynamic> row) {
      final Map<String, dynamic>? outlet = _embed(row['outlets']);
      final List<Object?> lines = row['sale_items'] is List<Object?>
          ? row['sale_items'] as List<Object?>
          : const <Object?>[];
      double items = 0;
      for (final Object? line in lines) {
        if (line is Map<String, dynamic>) {
          items += _decimal(line['qty']);
        }
      }
      final String id = row['id'] as String;
      final Map<String, dynamic>? balance = balances[id];
      final DateTime? cancelledAt = _maybeDate(row['cancelled_at']);
      final BillPaymentStatus status = cancelledAt != null
          ? BillPaymentStatus.cancelled
          : BillPaymentStatus.parse(balance?['payment_status']);
      return BillSummary(
        id: id,
        outletName: outlet?['name'] as String? ?? 'Unknown outlet',
        soldAt: _date(row['sold_at']),
        totalPaise: _int(row['total_paise']),
        items: items,
        paymentMethod: row['payment_method'] as String?,
        cancelledAt: cancelledAt,
        billNo: row['bill_no'] as String?,
        customerName: row['customer_name'] as String?,
        paymentStatus: status,
        outstandingPaise: cancelledAt != null
            ? 0
            : _int(balance?['outstanding_paise']),
      );
    }).toList();
  });

  /// One sale with its lines, for the detail page and the receipt.
  Future<Bill> bill(String saleId) => _guard(() async {
    final Map<String, dynamic>? row = await _client
        .from('sales')
        .select(
          'id, outlet_id, total_paise, payment_method, sold_at, cancelled_at, '
          'bill_no, customer_name, outlets(name), '
          'sale_items(qty, unit_price_paise, unit_cost_paise, '
          'products(name, unit))',
        )
        .eq('id', saleId)
        .maybeSingle();

    if (row == null) {
      throw const TenancyFailure('That sale is not in this shop.');
    }

    final Map<String, dynamic>? outlet = _embed(row['outlets']);
    final List<Object?> rawLines = row['sale_items'] is List<Object?>
        ? row['sale_items'] as List<Object?>
        : const <Object?>[];
    final Map<String, Map<String, dynamic>> balances = await _saleBalances(
      <String>[saleId],
    );
    final Map<String, dynamic>? balance = balances[saleId];
    final DateTime? cancelledAt = _maybeDate(row['cancelled_at']);
    final BillPaymentStatus status = cancelledAt != null
        ? BillPaymentStatus.cancelled
        : BillPaymentStatus.parse(balance?['payment_status']);

    return Bill(
      id: row['id'] as String,
      outletId: row['outlet_id'] as String?,
      outletName: outlet?['name'] as String? ?? 'Unknown outlet',
      soldAt: _date(row['sold_at']),
      totalPaise: _int(row['total_paise']),
      paymentMethod: row['payment_method'] as String?,
      cancelledAt: cancelledAt,
      billNo: row['bill_no'] as String?,
      customerName: row['customer_name'] as String?,
      paymentStatus: status,
      outstandingPaise: cancelledAt != null
          ? 0
          : _int(balance?['outstanding_paise']),
      lines: <BillLine>[
        for (final Object? line in rawLines)
          if (line is Map<String, dynamic>)
            BillLine(
              productName:
                  _embed(line['products'])?['name'] as String? ??
                  'Removed product',
              unit: _embed(line['products'])?['unit'] as String? ?? '',
              qty: _decimal(line['qty']),
              unitPricePaise: _int(line['unit_price_paise']),
              unitCostPaise: _int(line['unit_cost_paise']),
            ),
      ],
    );
  });

  /// The sale id behind a printed bill number, when this business has one.
  Future<String?> saleIdByBillNumber({
    required String businessId,
    required String billNo,
  }) => _guard(() async {
    final String normalised = normaliseBillNoInput(billNo);
    if (normalised.isEmpty) return null;
    final Map<String, dynamic>? row = await _client
        .from('sales')
        .select('id')
        .eq('business_id', businessId)
        .eq('bill_no', normalised)
        .maybeSingle();
    return row?['id'] as String?;
  });

  // --- business and membership actions ---------------------------------------

  Future<BusinessKey> createKey(String businessId, BusinessRole role) =>
      _guard(() async {
        final Map<String, dynamic> row = await _client
            .from('business_keys')
            .insert(<String, Object?>{
              'business_id': businessId,
              'role': role.name,
            })
            .select('id, code, role, created_at, expires_at, revoked_at')
            .single();
        return BusinessKey(
          id: row['id'] as String,
          code: row['code'] as String,
          role: BusinessRole.parse(row['role']),
          createdAt: _date(row['created_at']),
          expiresAt: _date(row['expires_at']),
          revoked: row['revoked_at'] != null,
        );
      });

  Future<void> revokeKey(String keyId) => _guard(() async {
    await _client.rpc<dynamic>(
      'revoke_business_key',
      params: <String, Object?>{'key_id': keyId},
    );
  });

  Future<void> decideJoin(
    String requestId, {
    required bool approve,
    String? note,
  }) => _guard(() async {
    await _client.rpc<dynamic>(
      'decide_join_request',
      params: <String, Object?>{
        'request_id': requestId,
        'approve': approve,
        'decision_note': note,
      },
    );
  });

  Future<void> setMemberActive(String membershipId, bool active) =>
      _guard(() async {
        await _client.rpc<dynamic>(
          'set_member_active',
          params: <String, Object?>{
            'membership_id': membershipId,
            'make_active': active,
          },
        );
      });

  Future<void> requestLeave(String businessId) => _guard(() async {
    await _client.rpc<dynamic>(
      'request_leave',
      params: <String, Object?>{'business_id': businessId},
    );
  });

  Future<void> deleteBusiness(String businessId) => _guard(() async {
    await _client.rpc<dynamic>(
      'delete_business',
      params: <String, Object?>{'business_id': businessId},
    );
  });

  // --- catalogue -------------------------------------------------------------

  Future<String> createProduct({
    required String businessId,
    required ProductDraft draft,
  }) => _guard(() async {
    final Map<String, dynamic> row = await _client
        .from('products')
        .insert(<String, Object?>{'business_id': businessId, ...draft.toRow()})
        .select('id')
        .single();
    return row['id'] as String;
  });

  Future<void> updateProduct(String productId, ProductDraft draft) => _guard(
    () async {
      await _client.from('products').update(draft.toRow()).eq('id', productId);
    },
  );

  /// Applies a reviewed catalogue import in one transaction.
  ///
  /// The database checks ownership and writes products and opening movements
  /// together; a failure rolls the whole file back. The outcome is what the
  /// function counted, not what the client expected.
  Future<ImportOutcome> importCatalogue({
    required String businessId,
    required List<Map<String, Object?>> rows,
  }) => _guard(() async {
    final Object? raw = await _client.rpc(
      'import_catalogue',
      params: <String, Object?>{'p_business': businessId, 'p_rows': rows},
    );
    final Map<String, dynamic> result = raw as Map<String, dynamic>;
    return ImportOutcome(
      created: _int(result['created']),
      updated: _int(result['updated']),
      movements: _int(result['movements']),
    );
  });

  Future<void> deactivateProduct(String productId) => _guard(() async {
    await _client
        .from('products')
        .update(<String, Object?>{'active': false})
        .eq('id', productId);
  });

  /// The price and cost changes recorded in a window, newest first.
  ///
  /// The actor comes back null for an employee reading a colleague's change,
  /// because the database hides another person's profile from a non-owner.
  Future<List<PriceChange>> priceChanges({
    required String businessId,
    required DateTime since,
    required DateTime until,
  }) => _guard(() async {
    final List<Map<String, dynamic>> rows = await _client
        .from('price_changes')
        .select(
          'id, old_price_paise, new_price_paise, old_cost_paise, '
          'new_cost_paise, changed_at, products(name), profiles(full_name)',
        )
        .eq('business_id', businessId)
        .gte('changed_at', since.toUtc().toIso8601String())
        .lt('changed_at', until.toUtc().toIso8601String())
        // A price history is read in pages of days, not downloaded whole.
        .order('changed_at', ascending: false)
        .limit(300);
    return rows.map((Map<String, dynamic> row) {
      final Map<String, dynamic>? product = _embed(row['products']);
      final Map<String, dynamic>? actor = _embed(row['profiles']);
      return PriceChange(
        id: row['id'] as String,
        productName: product?['name'] as String? ?? 'Removed product',
        oldPricePaise: _int(row['old_price_paise']),
        newPricePaise: _int(row['new_price_paise']),
        oldCostPaise: _int(row['old_cost_paise']),
        newCostPaise: _int(row['new_cost_paise']),
        changedAt: _date(row['changed_at']),
        actorName: actor?['full_name'] as String?,
      );
    }).toList();
  });

  /// Applies a percentage to list prices in one transaction; returns how many
  /// products moved.
  Future<int> bulkUpdatePrices({
    required String businessId,
    required int percent,
    int roundToPaise = 100,
    String? category,
  }) => _guard(() async {
    final Object? raw = await _client.rpc(
      'bulk_update_prices',
      params: <String, Object?>{
        'p_business': businessId,
        'p_percent': percent,
        'p_round_to': roundToPaise,
        'p_category': category,
      },
    );
    return _int(raw);
  });

  Future<String> requestProductChange({
    required String businessId,
    required ChangeKind kind,
    String? productId,
    ProductDraft? draft,
    OpeningStock? openingStock,
  }) => _guard(() async {
    final Map<String, Object?> payload = <String, Object?>{
      ...?draft?.toRow(),
      ...?openingStock?.toRow(),
    };
    final Object? raw = await _client.rpc(
      'request_product_change',
      params: <String, Object?>{
        'business_id': businessId,
        'kind': kind.name,
        'product_id': productId,
        'payload': payload,
      },
    );
    return raw as String;
  });

  Future<void> decideChange(
    String requestId, {
    required bool approve,
    String? note,
  }) => _guard(() async {
    await _client.rpc<dynamic>(
      'decide_change_request',
      params: <String, Object?>{
        'request_id': requestId,
        'approve': approve,
        'decision_note': note,
      },
    );
  });

  // --- outlets and stock -----------------------------------------------------

  Future<void> addOutlet({
    required String businessId,
    required String name,
    String? address,
  }) => _guard(() async {
    await _client.from('outlets').insert(<String, Object?>{
      'business_id': businessId,
      'name': name,
      'address': address,
    });
  });

  Future<void> updateOutlet(
    String outletId, {
    required String name,
    String? address,
    required bool active,
  }) => _guard(() async {
    await _client
        .from('outlets')
        .update(<String, Object?>{
          'name': name,
          'address': address,
          'active': active,
        })
        .eq('id', outletId);
  });

  Future<void> transferStock({
    required String productId,
    required String fromOutlet,
    required String toOutlet,
    required double qty,
    String? note,
  }) => _guard(() async {
    await _client.rpc<dynamic>(
      'transfer_stock',
      params: <String, Object?>{
        'product_id': productId,
        'from_outlet': fromOutlet,
        'to_outlet': toOutlet,
        'qty': qty,
        'note': note,
      },
    );
  });

  Future<void> recordStock({
    required String businessId,
    required String outletId,
    required String productId,
    required String kind,
    required double qty,
    int? costPaise,
    String? note,
  }) => _guard(() async {
    await _client.rpc<dynamic>(
      'record_stock',
      params: <String, Object?>{
        'p_business': businessId,
        'p_outlet': outletId,
        'p_product': productId,
        'p_kind': kind,
        'p_qty': qty,
        'p_unit_cost': costPaise,
        'p_note': note,
      },
    );
  });

  /// Records the sale and returns its id so the till can open its bill.
  ///
  /// A `credit` sale names a customer and may carry a deposit in
  /// [amountPaidPaise]; the rest becomes the customer's balance. The optional
  /// [clientRequestId] lets a retried tap return the same sale instead of
  /// ringing it twice.
  Future<String> recordSale({
    required String businessId,
    required String outletId,
    required List<SaleLineDraft> lines,
    String? paymentMethod,
    String? customerId,
    String? customerName,
    int? amountPaidPaise,
    String? clientRequestId,
    String? depositMethod,
  }) => _guard(() async {
    final Object? raw = await _client.rpc<dynamic>(
      'record_sale',
      params: <String, Object?>{
        'p_business': businessId,
        'p_outlet': outletId,
        'p_lines': lines.map((SaleLineDraft line) => line.toJson()).toList(),
        'p_payment_method': paymentMethod,
        'p_customer_id': customerId,
        'p_customer_name': customerName,
        'p_amount_paid_paise': amountPaidPaise,
        'p_client_request_id': clientRequestId,
        'p_deposit_method': depositMethod,
      },
    );
    return raw as String;
  });

  /// Cancels one sale, returning its stock and logging the cancellation.
  Future<void> cancelSale(String saleId) => _guard(() async {
    await _client.rpc<dynamic>(
      'cancel_sale',
      params: <String, Object?>{'p_sale': saleId},
    );
  });

  // --- customers and credit --------------------------------------------------

  /// Every customer in the business with what they still owe.
  Future<List<Customer>> customers(String businessId) => _guard(() async {
    final List<Map<String, dynamic>> rows = await _client
        .from('customer_balances')
        .select(
          'customer_id, business_id, name, phone, active, outstanding_paise, '
          'open_bill_count, oldest_due_at',
        )
        .eq('business_id', businessId)
        .order('name');
    return rows.map(_customer).toList();
  });

  Future<String> createCustomer({
    required String businessId,
    required String name,
    String? phone,
  }) => _guard(() async {
    final Object? raw = await _client.rpc<dynamic>(
      'create_customer',
      params: <String, Object?>{
        'p_business': businessId,
        'p_name': name,
        'p_phone': phone,
      },
    );
    return raw as String;
  });

  /// The bills on one customer's ledger, newest first as `customer_bills`
  /// returns them.
  Future<List<CustomerBill>> customerBills(String customerId) =>
      _guard(() async {
        final Object? raw = await _client.rpc<dynamic>(
          'customer_bills',
          params: <String, Object?>{'p_customer': customerId},
        );
        return sortCustomerBillsNewestFirst(_rows(raw).map(_customerBill));
      });

  Future<String> recordCustomerPayment({
    required String businessId,
    required String customerId,
    required int amountPaise,
    required String method,
    required String outletId,
    String? saleId,
    String? note,
    String? clientRequestId,
  }) => _guard(() async {
    final Object? raw = await _client.rpc<dynamic>(
      'record_customer_payment',
      params: <String, Object?>{
        'p_business': businessId,
        'p_customer': customerId,
        'p_amount_paise': amountPaise,
        'p_method': method,
        'p_outlet': outletId,
        'p_sale': saleId,
        'p_note': note,
        'p_client_request_id': clientRequestId,
      },
    );
    return raw as String;
  });

  // --- suppliers and purchases -----------------------------------------------

  /// Every supplier in the business with the balance due to them.
  Future<List<SupplierBalance>> suppliers(String businessId) =>
      _guard(() async {
        final List<Map<String, dynamic>> rows = await _client
            .from('supplier_balances')
            .select(
              'supplier_id, business_id, name, phone, active, billed_paise, '
              'paid_paise, outstanding_paise, open_bill_count, oldest_open_at, '
              'last_bill_at',
            )
            .eq('business_id', businessId)
            .order('name');
        return rows.map(_supplierBalance).toList();
      });

  Future<String> createSupplier({
    required String businessId,
    required String name,
    String? phone,
    String? email,
    String? address,
  }) => _guard(() async {
    final Object? raw = await _client.rpc<dynamic>(
      'create_supplier',
      params: <String, Object?>{
        'p_business': businessId,
        'p_name': name,
        'p_phone': phone,
        'p_email': email,
        'p_address': address,
      },
    );
    return raw as String;
  });

  /// Records a purchase from a supplier: receives stock at the named outlets,
  /// adds the invoice total (lines plus adjustment) and any payment made now.
  Future<String> recordPurchase({
    required String businessId,
    required String supplierId,
    required List<PurchaseLineDraft> lines,
    String? invoiceNo,
    DateTime? purchasedAt,
    DateTime? dueDate,
    int adjustmentPaise = 0,
    int paidNowPaise = 0,
    String paymentMethod = 'cash',
    String? note,
    String? clientRequestId,
  }) => _guard(() async {
    final Object? raw = await _client.rpc<dynamic>(
      'record_purchase',
      params: <String, Object?>{
        'p_business': businessId,
        'p_supplier': supplierId,
        'p_lines': lines
            .map((PurchaseLineDraft line) => line.toJson())
            .toList(),
        'p_invoice_no': invoiceNo,
        if (purchasedAt != null)
          'p_purchased_at': purchasedAt.toUtc().toIso8601String(),
        'p_due_date': dueDate == null ? null : _dateOnly(dueDate),
        'p_adjustment_paise': adjustmentPaise,
        'p_paid_now_paise': paidNowPaise,
        'p_payment_method': paymentMethod,
        'p_note': note,
        'p_client_request_id': clientRequestId,
      },
    );
    return raw as String;
  });

  Future<String> recordSupplierPayment({
    required String purchaseId,
    required int amountPaise,
    required String method,
    DateTime? paidAt,
    String? reference,
    String? note,
    String? clientRequestId,
  }) => _guard(() async {
    final Object? raw = await _client.rpc<dynamic>(
      'record_supplier_payment',
      params: <String, Object?>{
        'p_purchase': purchaseId,
        'p_amount_paise': amountPaise,
        'p_method': method,
        if (paidAt != null) 'p_paid_at': paidAt.toUtc().toIso8601String(),
        'p_reference': reference,
        'p_note': note,
        'p_client_request_id': clientRequestId,
      },
    );
    return raw as String;
  });

  /// Purchase invoices with what is still due, newest first.
  Future<List<PurchaseBalance>> purchaseBalances(
    String businessId, {
    String? supplierId,
  }) => _guard(() async {
    var query = _client
        .from('purchase_balances')
        .select(
          'purchase_id, business_id, supplier_id, supplier_name, invoice_no, '
          'purchased_at, due_date, total_paise, voided_at, paid_paise, '
          'balance_paise, status',
        )
        .eq('business_id', businessId);
    if (supplierId != null) query = query.eq('supplier_id', supplierId);
    final List<Map<String, dynamic>> rows = await query.order(
      'purchased_at',
      ascending: false,
    );
    return rows.map(_purchaseBalance).toList();
  });

  Future<void> voidSupplierPayment(String paymentId, {String? reason}) =>
      _guard(() async {
        await _client.rpc<dynamic>(
          'void_supplier_payment',
          params: <String, Object?>{'p_payment': paymentId, 'p_reason': reason},
        );
      });

  Future<void> voidPurchase(String purchaseId, {String? reason}) => _guard(
    () async {
      await _client.rpc<dynamic>(
        'void_purchase',
        params: <String, Object?>{'p_purchase': purchaseId, 'p_reason': reason},
      );
    },
  );

  // --- expenses --------------------------------------------------------------

  /// The business's expenses, newest first.
  ///
  /// Deliberately uncapped: Finance Overview totals approved expenses for a
  /// period from this list, so a row limit would silently undercount the
  /// period's net profit.
  Future<List<Expense>> expenses(String businessId) => _guard(() async {
    final List<Map<String, dynamic>> rows = await _client
        .from('expenses')
        .select(
          'id, business_id, outlet_id, category, payee, note, amount_paise, '
          'paid_from, status, created_by, created_at, decided_by, decided_at, '
          'decision_note, voided_at, void_reason, incurred_on, payer_user_id',
        )
        .eq('business_id', businessId)
        .order('incurred_on', ascending: false);
    final List<Expense> list = rows.map(_expense).toList();
    list.sort((Expense a, Expense b) {
      final int byDate = b.incurredOn.compareTo(a.incurredOn);
      return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
    });
    return list;
  });

  Future<String> createExpense({
    required String businessId,
    required int amountPaise,
    required String category,
    required String paidFrom,
    String? outletId,
    String? payee,
    String? note,
    DateTime? incurredOn,
    String? clientRequestId,
  }) => _guard(() async {
    final Object? raw = await _client.rpc<dynamic>(
      'create_expense',
      params: <String, Object?>{
        'p_business': businessId,
        'p_amount_paise': amountPaise,
        'p_category': category,
        'p_paid_from': paidFrom,
        'p_outlet': outletId,
        'p_payee': payee,
        'p_note': note,
        if (incurredOn != null) 'p_incurred_on': _dateOnly(incurredOn),
        'p_client_request_id': clientRequestId,
      },
    );
    return raw as String;
  });

  Future<void> decideExpense(
    String expenseId, {
    required bool approve,
    String? note,
  }) => _guard(() async {
    await _client.rpc<dynamic>(
      'decide_expense',
      params: <String, Object?>{
        'p_expense': expenseId,
        'p_approve': approve,
        'p_note': note,
      },
    );
  });

  Future<void> voidExpense(String expenseId, {String? reason}) =>
      _guard(() async {
        await _client.rpc<dynamic>(
          'void_expense',
          params: <String, Object?>{'p_expense': expenseId, 'p_reason': reason},
        );
      });

  // --- developer -------------------------------------------------------------

  Future<bool> amIPlatformAdmin() => _guard(() async {
    final Object? raw = await _client.rpc('am_i_platform_admin');
    return raw == true;
  });

  Future<List<BusinessDirectoryEntry>> developerDirectory() => _guard(() async {
    final Object? raw = await _client.rpc('admin_business_directory');
    return _rows(raw)
        .map(
          (Map<String, dynamic> row) => BusinessDirectoryEntry(
            businessId: row['business_id'] as String,
            name: row['name'] as String,
            createdAt: _date(row['created_at']),
            deletedAt: _maybeDate(row['deleted_at']),
            outletCount: _int(row['outlet_count']),
            ownerCount: _int(row['owner_count']),
            employeeCount: _int(row['employee_count']),
            ownerNames: row['owner_names'] as String? ?? 'Nobody',
            outletNames: row['outlet_names'] as String? ?? 'None',
            lastSaleAt: _maybeDate(row['last_sale_at']),
          ),
        )
        .toList();
  });

  Future<List<LeaveRequest>> developerLeaveQueue() => _guard(() async {
    final Object? raw = await _client.rpc('admin_leave_requests');
    return _rows(raw)
        .map(
          (Map<String, dynamic> row) => LeaveRequest(
            id: row['request_id'] as String,
            businessId: row['business_id'] as String,
            businessName: row['business_name'] as String,
            userId: row['user_id'] as String,
            memberName: row['member_name'] as String? ?? 'An owner',
            status: RequestStatus.pending,
            requestedAt: _date(row['requested_at']),
          ),
        )
        .toList();
  });

  Future<void> decideLeave(
    String requestId, {
    required bool approve,
    String? note,
  }) => _guard(() async {
    await _client.rpc<dynamic>(
      'admin_decide_leave',
      params: <String, Object?>{
        'request_id': requestId,
        'approve': approve,
        'decision_note': note,
      },
    );
  });

  // --- internals -------------------------------------------------------------

  /// Reads the payment status and balance for a batch of sales in one query.
  Future<Map<String, Map<String, dynamic>>> _saleBalances(
    Iterable<String> saleIds,
  ) async {
    final List<String> ids = saleIds.toSet().toList();
    if (ids.isEmpty) return const <String, Map<String, dynamic>>{};
    final List<Map<String, dynamic>> rows = await _client
        .from('sale_balances')
        .select(
          'sale_id, total_paise, paid_paise, outstanding_paise, payment_status',
        )
        .inFilter('sale_id', ids);
    return <String, Map<String, dynamic>>{
      for (final Map<String, dynamic> row in rows)
        if (row['sale_id'] is String) row['sale_id'] as String: row,
    };
  }

  static String _dateOnly(DateTime value) {
    final DateTime local = value.toLocal();
    String two(int number) => number.toString().padLeft(2, '0');
    return '${local.year.toString().padLeft(4, '0')}-'
        '${two(local.month)}-${two(local.day)}';
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on TenancyFailure {
      rethrow;
    } on PostgrestException catch (error) {
      // The barcode index is the one constraint a shopkeeper can actually fix.
      // Everything else keeps the server's wording so a real problem is not
      // hidden behind a friendly sentence that does not apply.
      if (error.code == '23505' &&
          error.message.toLowerCase().contains('barcode')) {
        throw const TenancyFailure(
          'That barcode is already linked to another product.',
        );
      }
      throw TenancyFailure(error.message);
    } on AuthException catch (error) {
      throw TenancyFailure(error.message);
    } on Exception {
      throw const TenancyFailure(
        'Cannot reach the server. Check your connection and try again.',
      );
    }
  }

  static Customer _customer(Map<String, dynamic> row) => Customer(
    id: row['customer_id'] as String,
    businessId: row['business_id'] as String,
    name: row['name'] as String,
    phone: row['phone'] as String?,
    active: row['active'] as bool? ?? true,
    outstandingPaise: _int(row['outstanding_paise']),
    openBillCount: _int(row['open_bill_count']),
    oldestDueAt: _maybeDate(row['oldest_open_at'] ?? row['oldest_due_at']),
  );

  static CustomerBill _customerBill(Map<String, dynamic> row) {
    final int total = _int(row['total_paise']);
    final int outstanding = _int(row['outstanding_paise']);
    final int paid = row['paid_paise'] == null
        ? (total - outstanding < 0 ? 0 : total - outstanding)
        : _int(row['paid_paise']);
    return CustomerBill(
      saleId: row['sale_id'] as String,
      billNo: row['bill_no'] as String? ?? '',
      soldAt: _date(row['sold_at']),
      outletName: row['outlet_name'] as String? ?? 'Unknown outlet',
      totalPaise: total,
      paidPaise: paid,
      outstandingPaise: outstanding,
      paymentStatus: BillPaymentStatus.parse(row['payment_status']),
    );
  }

  static SupplierBalance _supplierBalance(Map<String, dynamic> row) =>
      SupplierBalance(
        id: row['supplier_id'] as String,
        businessId: row['business_id'] as String,
        name: row['name'] as String,
        phone: row['phone'] as String?,
        active: row['active'] as bool? ?? true,
        billedPaise: _int(row['billed_paise']),
        paidPaise: _int(row['paid_paise']),
        outstandingPaise: _int(row['outstanding_paise']),
        billCount: _int(row['open_bill_count']),
        oldestOpenAt: _maybeDate(row['oldest_open_at']),
        lastBillAt: _maybeDate(row['last_bill_at']),
      );

  static PurchaseBalance _purchaseBalance(Map<String, dynamic> row) {
    final int total = _int(row['total_paise']);
    final int paid = _int(row['paid_paise']);
    final int balance = row['balance_paise'] == null
        ? (total - paid < 0 ? 0 : total - paid)
        : _int(row['balance_paise']);
    final DateTime? voidedAt = _maybeDate(row['voided_at']);
    final Object? rawStatus = row['status'];
    final String status = rawStatus == null
        ? (voidedAt != null
              ? 'voided'
              : balance <= 0
              ? 'paid'
              : paid > 0
              ? 'partially_paid'
              : 'pending')
        : '$rawStatus';
    return PurchaseBalance(
      id: row['purchase_id'] as String,
      businessId: row['business_id'] as String,
      supplierId: row['supplier_id'] as String,
      supplierName: row['supplier_name'] as String? ?? 'Unknown supplier',
      invoiceNo: row['invoice_no'] as String?,
      purchasedAt: _date(row['purchased_at']),
      dueDate: _maybeDate(row['due_date']),
      totalPaise: total,
      paidPaise: paid,
      balancePaise: balance,
      status: status,
      voidedAt: voidedAt,
    );
  }

  static Expense _expense(Map<String, dynamic> row) => Expense(
    id: row['id'] as String,
    businessId: row['business_id'] as String,
    outletId: row['outlet_id'] as String?,
    category: row['category'] as String? ?? '',
    payee: row['payee'] as String? ?? '',
    note: row['note'] as String? ?? '',
    amountPaise: _int(row['amount_paise']),
    paidFrom: row['paid_from'] as String? ?? '',
    status: ExpenseStatus.parse(row['status']),
    createdBy: row['created_by'] as String?,
    createdAt: _date(row['created_at']),
    decidedBy: row['decided_by'] as String?,
    decidedAt: _maybeDate(row['decided_at']),
    decisionNote: row['decision_note'] as String?,
    voidedAt: _maybeDate(row['voided_at']),
    voidReason: row['void_reason'] as String?,
    incurredOn: _date(row['incurred_on']),
    payerUserId: row['payer_user_id'] as String?,
  );

  static Outlet _outlet(Map<String, dynamic> row) => Outlet(
    id: row['id'] as String,
    businessId: row['business_id'] as String,
    name: row['name'] as String,
    address: row['address'] as String?,
    active: row['active'] as bool,
  );

  static Product _product(Map<String, dynamic> row) => Product(
    id: row['id'] as String,
    businessId: row['business_id'] as String,
    barcode: row['barcode'] as String?,
    name: row['name'] as String,
    category: row['category'] as String?,
    unit: row['unit'] as String? ?? 'pc',
    costPaise: _int(row['cost_paise']),
    pricePaise: _int(row['price_paise']),
    reorderPoint: _decimal(row['reorder_point']),
    active: row['active'] as bool,
    createdAt: _maybeDate(row['created_at']),
    pricing: PricingConfig.fromRow(row),
  );

  static JoinRequest _joinRequest(Map<String, dynamic> row) => JoinRequest(
    id: row['id'] as String,
    businessId: row['business_id'] as String,
    userId: row['user_id'] as String,
    memberName: row['member_name'] as String? ?? 'Someone',
    role: BusinessRole.parse(row['role']),
    status: RequestStatus.parse(row['status']),
    requestedAt: _date(row['requested_at']),
    note: row['note'] as String?,
  );

  static OutletSnapshot _outletSnapshot(Map<String, dynamic> row) =>
      OutletSnapshot(
        outletId: row['outlet_id'] as String,
        name: row['outlet_name'] as String,
        revenuePaise: _int(row['revenue_paise']),
        saleCount: _int(row['sale_count']),
        itemsSold: _decimal(row['items_sold']),
        cogsPaise: _int(row['cogs_paise']),
        stockValuePaise: _int(row['stock_value_paise']),
        lowStockCount: _int(row['low_stock_count']),
      );

  static ActivityEvent _activity(Map<String, dynamic> row) => ActivityEvent(
    occurredAt: _date(row['occurred_at']),
    actorName: row['actor_name'] as String? ?? 'Unknown',
    action: row['action'] as String,
    detail: _map(row['detail']),
  );

  static BusinessSummary _summary(Map<String, dynamic>? row) {
    if (row == null) {
      return const BusinessSummary(
        revenuePaise: 0,
        cogsPaise: 0,
        saleCount: 0,
        itemsSold: 0,
        stockValuePaise: 0,
        lowStockCount: 0,
        outletCount: 0,
        productCount: 0,
      );
    }
    return BusinessSummary(
      revenuePaise: _int(row['revenue_paise']),
      cogsPaise: _int(row['cogs_paise']),
      saleCount: _int(row['sale_count']),
      itemsSold: _decimal(row['items_sold']),
      stockValuePaise: _int(row['stock_value_paise']),
      lowStockCount: _int(row['low_stock_count']),
      outletCount: _int(row['outlet_count']),
      productCount: _int(row['product_count']),
    );
  }

  static Map<String, dynamic>? _first(Object? raw) {
    final List<Map<String, dynamic>> rows = _rows(raw);
    return rows.isEmpty ? null : rows.first;
  }

  static List<Map<String, dynamic>> _rows(Object? raw) {
    if (raw is! List<Object?>) return const <Map<String, dynamic>>[];
    return raw
        .map(
          (Object? row) =>
              row is Map<String, dynamic> ? row : <String, dynamic>{},
        )
        .toList();
  }

  static Map<String, Object?> _map(Object? raw) {
    if (raw is Map<String, dynamic>) {
      return raw.map(
        (String key, dynamic value) =>
            MapEntry<String, Object?>(key, value as Object?),
      );
    }
    return const <String, Object?>{};
  }

  static List<String> _textList(Object? raw) {
    if (raw is List<Object?>) {
      return <String>[
        for (final Object? item in raw)
          if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
      ];
    }
    if (raw is String && raw.trim().isNotEmpty) {
      return raw
          .split(',')
          .map((String name) => name.trim())
          .where((String name) => name.isNotEmpty)
          .toList();
    }
    return const <String>[];
  }

  static int _int(Object? raw) {
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw) ?? 0;
    return 0;
  }

  static Map<String, dynamic>? _embed(Object? raw) {
    if (raw is Map<String, dynamic>) return raw;
    return null;
  }

  static double _decimal(Object? raw) {
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw) ?? 0;
    return 0;
  }

  static DateTime _date(Object? raw) => DateTime.parse(raw as String).toLocal();

  static DateTime? _maybeDate(Object? raw) =>
      raw is String ? DateTime.parse(raw).toLocal() : null;
}

/// A key an owner has minted but nobody has spent.
class BusinessKey {
  const BusinessKey({
    required this.id,
    required this.code,
    required this.role,
    required this.createdAt,
    required this.expiresAt,
    required this.revoked,
  });

  final String id;
  final String code;
  final BusinessRole role;
  final DateTime createdAt;
  final DateTime expiresAt;
  final bool revoked;

  bool get isOpen => !revoked && expiresAt.isAfter(DateTime.now());
}

/// The fields a product form edits.
///
/// SKU is deliberately absent: it is an internal identifier the database
/// generates, not something a shopkeeper should have to invent before they can
/// add an item.
class ProductDraft {
  ProductDraft({
    required this.name,
    required this.unit,
    required this.pricing,
    required this.reorderPoint,
    this.manualPurchaseCostPaise = 0,
    this.barcode,
    this.category,
  }) : prices = calculateProductPrices(
         pricing: pricing,
         manualPurchaseCostPaise: manualPurchaseCostPaise,
       );

  final String name;
  final String? barcode;
  final String? category;
  final String unit;

  /// The pricing configuration the product keeps; the price and cost below are
  /// worked out from it rather than typed independently.
  final PricingConfig pricing;

  /// What the shopkeeper paid, used by the margin method. The discount method
  /// calculates its purchase cost from MRP and its purchasing discount.
  final int manualPurchaseCostPaise;

  final double reorderPoint;

  /// The calculated money, kept for every existing sale, stock and report path.
  final ProductPrices prices;

  int get costPaise => prices.purchasingPricePaise;
  int get pricePaise => prices.sellingPricePaise;

  Map<String, Object?> toRow() => <String, Object?>{
    'name': name,
    'barcode': barcode,
    'category': category,
    'unit': unit,
    'cost_paise': costPaise,
    'price_paise': pricePaise,
    'reorder_point': reorderPoint,
    ...pricing.toRow(),
  };
}

/// Stock that belongs to a product but is recorded at the same moment.
///
/// An owner writes it straight after the insert. An employee sends it inside
/// the change request, so one approval creates the product and its opening
/// stock together instead of asking them to come back later.
class OpeningStock {
  const OpeningStock({required this.outletId, required this.qty});

  final String outletId;
  final double qty;

  Map<String, Object?> toRow() => <String, Object?>{
    'opening_outlet': outletId,
    'opening_qty': qty,
  };
}

/// One line in a sale.
class SaleLineDraft {
  const SaleLineDraft({
    required this.productId,
    required this.qty,
    required this.unitPricePaise,
  });

  final String productId;
  final double qty;
  final int unitPricePaise;

  Map<String, Object?> toJson() => <String, Object?>{
    'product_id': productId,
    'qty': qty,
    'unit_price_paise': unitPricePaise,
  };
}
