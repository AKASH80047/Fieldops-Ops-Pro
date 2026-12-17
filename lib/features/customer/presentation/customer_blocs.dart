import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/network/api_client.dart';
import '../data/customer_repository.dart';
import '../domain/customer_models.dart';

sealed class DashboardEvent extends Equatable {
  const DashboardEvent();
  @override
  List<Object?> get props => [];
}

class DashboardLoaded extends DashboardEvent {}

class DashboardState extends Equatable {
  const DashboardState({
    this.loading = false,
    this.categories = const [],
    this.services = const [],
    this.bookings = const [],
    this.addresses = const [],
    this.account,
    this.error,
    this.sessionExpired = false,
  });

  final bool loading;
  final List<ServiceCategoryItem> categories;
  final List<ServiceItem> services;
  final List<CustomerBooking> bookings;
  final List<CustomerAddress> addresses;
  final CustomerAccount? account;
  final String? error;
  final bool sessionExpired;

  CustomerBooking? get upcomingBooking => bookings
      .where(
        (b) => const {
          'PENDING',
          'CONFIRMED',
          'ASSIGNED',
          'IN_PROGRESS',
        }.contains((b.rawStatus ?? '').toUpperCase()),
      )
      .firstOrNull;

  @override
  List<Object?> get props => [
    loading,
    categories,
    services,
    bookings,
    addresses,
    account,
    error,
    sessionExpired,
  ];
}

class CustomerDashboardBloc extends Bloc<DashboardEvent, DashboardState> {
  CustomerDashboardBloc(this.repo) : super(const DashboardState()) {
    on<DashboardLoaded>((e, emit) async {
      emit(
        DashboardState(
          loading: true,
          categories: state.categories,
          services: state.services,
          bookings: state.bookings,
          addresses: state.addresses,
          account: state.account,
        ),
      );
      try {
        final categoriesFuture = repo.categories();
        final servicesFuture = repo.services();
        final bookingsFuture = repo.bookings();
        final addressesFuture = repo.addresses();
        final accountFuture = repo.account();
        emit(
          DashboardState(
            categories: await categoriesFuture,
            services: await servicesFuture,
            bookings: await bookingsFuture,
            addresses: await addressesFuture,
            account: await accountFuture,
          ),
        );
      } on ApiException catch (error) {
        emit(
          DashboardState(
            categories: state.categories,
            services: state.services,
            bookings: state.bookings,
            addresses: state.addresses,
            account: state.account,
            sessionExpired: error.status == 401,
            error: error.status == 401
                ? 'Your session expired. Please sign in again.'
                : error.message,
          ),
        );
      } catch (_) {
        emit(
          DashboardState(
            categories: state.categories,
            services: state.services,
            bookings: state.bookings,
            addresses: state.addresses,
            account: state.account,
            error: 'Could not load services and bookings.',
          ),
        );
      }
    });
  }
  final CustomerRepository repo;
}

sealed class ServiceEvent extends Equatable {
  const ServiceEvent();
  @override
  List<Object?> get props => [];
}

class ServicesLoaded extends ServiceEvent {
  const ServicesLoaded({this.categoryId, this.limit = 20});
  final String? categoryId;
  final int limit;
  @override
  List<Object?> get props => [categoryId, limit];
}

class ServicesNextPageLoaded extends ServiceEvent {}

class ServiceQueryChanged extends ServiceEvent {
  const ServiceQueryChanged(this.query, this.category);
  final String query, category;
  @override
  List<Object?> get props => [query, category];
}

class ServiceState extends Equatable {
  const ServiceState(
    this.all,
    this.visible, {
    this.loading = false,
    this.loadingMore = false,
    this.hasMore = false,
    this.page = 1,
    this.total = 0,
    this.error,
    this.sessionExpired = false,
  });

  final List<ServiceItem> all, visible;
  final bool loading, loadingMore, hasMore, sessionExpired;
  final int page, total;
  final String? error;

  @override
  List<Object?> get props => [
    all,
    visible,
    loading,
    loadingMore,
    hasMore,
    page,
    total,
    error,
    sessionExpired,
  ];
}

class ServiceListingBloc extends Bloc<ServiceEvent, ServiceState> {
  ServiceListingBloc(this.repo)
    : super(const ServiceState([], [], loading: true)) {
    String currentQuery = '';
    String currentCategory = 'All';
    String? currentCategoryId;
    int currentLimit = 20;

    List<ServiceItem> applyFilters(List<ServiceItem> items) {
      final q = currentQuery.toLowerCase();
      return items
          .where(
            (x) =>
                (currentCategory == 'All' || x.category == currentCategory) &&
                (q.isEmpty ||
                    x.name.toLowerCase().contains(q) ||
                    (x.description ?? '').toLowerCase().contains(q)),
          )
          .toList();
    }

    on<ServicesLoaded>((e, emit) async {
      currentCategoryId = e.categoryId;
      currentLimit = e.limit;
      emit(
        ServiceState(
          state.all,
          state.visible,
          loading: true,
          page: 1,
          total: state.total,
        ),
      );
      try {
        final pageResult = await repo.servicesPage(
          page: 1,
          limit: e.limit,
          categoryId: e.categoryId,
        );
        emit(
          ServiceState(
            pageResult.items,
            applyFilters(pageResult.items),
            hasMore: pageResult.hasMore,
            page: pageResult.page,
            total: pageResult.total,
          ),
        );
      } on ApiException catch (error) {
        emit(
          ServiceState(
            state.all,
            state.visible,
            sessionExpired: error.status == 401,
            error: error.status == 401
                ? 'Your session expired. Please sign in again.'
                : error.message,
          ),
        );
      } catch (_) {
        emit(
          ServiceState(
            state.all,
            state.visible,
            error: 'Could not load services.',
          ),
        );
      }
    });

    on<ServicesNextPageLoaded>((e, emit) async {
      if (state.loading || state.loadingMore || !state.hasMore) return;
      emit(
        ServiceState(
          state.all,
          state.visible,
          loadingMore: true,
          hasMore: state.hasMore,
          page: state.page,
          total: state.total,
        ),
      );
      try {
        final nextPage = state.page + 1;
        final pageResult = await repo.servicesPage(
          page: nextPage,
          limit: currentLimit,
          categoryId: currentCategoryId,
        );
        final merged = [
          ...state.all,
          ...pageResult.items.where(
            (item) => !state.all.any((existing) => existing.id == item.id),
          ),
        ];
        emit(
          ServiceState(
            merged,
            applyFilters(merged),
            hasMore: pageResult.hasMore,
            page: pageResult.page,
            total: pageResult.total,
          ),
        );
      } on ApiException catch (error) {
        emit(
          ServiceState(
            state.all,
            state.visible,
            hasMore: state.hasMore,
            page: state.page,
            total: state.total,
            sessionExpired: error.status == 401,
            error: error.message,
          ),
        );
      } catch (_) {
        emit(
          ServiceState(
            state.all,
            state.visible,
            hasMore: state.hasMore,
            page: state.page,
            total: state.total,
            error: 'Could not load more services.',
          ),
        );
      }
    });

    on<ServiceQueryChanged>((e, emit) {
      currentQuery = e.query;
      currentCategory = e.category;
      emit(
        ServiceState(
          state.all,
          applyFilters(state.all),
          hasMore: state.hasMore,
          page: state.page,
          total: state.total,
        ),
      );
    });
  }
  final CustomerRepository repo;
}

sealed class HistoryEvent extends Equatable {
  const HistoryEvent();
  @override
  List<Object?> get props => [];
}

class HistoryLoaded extends HistoryEvent {}

class HistoryFiltered extends HistoryEvent {
  const HistoryFiltered(this.filter);
  final String filter;
  @override
  List<Object?> get props => [filter];
}

class HistoryState extends Equatable {
  const HistoryState(
    this.all,
    this.visible, {
    this.loading = false,
    this.filter = 'All',
    this.error,
    this.sessionExpired = false,
  });

  final List<CustomerBooking> all, visible;
  final bool loading, sessionExpired;
  final String filter;
  final String? error;

  @override
  List<Object?> get props => [
    all,
    visible,
    loading,
    filter,
    error,
    sessionExpired,
  ];
}

class BookingHistoryBloc extends Bloc<HistoryEvent, HistoryState> {
  BookingHistoryBloc(this.repo) : super(const HistoryState([], [])) {
    List<CustomerBooking> applyFilter(
      List<CustomerBooking> items,
      String filter,
    ) => filter == 'All'
        ? items
        : items.where((x) => x.status == filter).toList();

    on<HistoryLoaded>((e, emit) async {
      emit(
        HistoryState(
          state.all,
          state.visible,
          loading: true,
          filter: state.filter,
        ),
      );
      try {
        final x = await repo.bookings();
        emit(HistoryState(x, applyFilter(x, state.filter), filter: state.filter));
      } on ApiException catch (error) {
        emit(
          HistoryState(
            state.all,
            state.visible,
            filter: state.filter,
            sessionExpired: error.status == 401,
            error: error.status == 401
                ? 'Your session expired. Please sign in again.'
                : error.message,
          ),
        );
      } catch (_) {
        emit(
          HistoryState(
            state.all,
            state.visible,
            filter: state.filter,
            error: 'Could not load bookings.',
          ),
        );
      }
    });
    on<HistoryFiltered>(
      (e, emit) => emit(
        HistoryState(
          state.all,
          applyFilter(state.all, e.filter),
          filter: e.filter,
        ),
      ),
    );
  }
  final CustomerRepository repo;
}

class NotificationsBloc extends Cubit<int> {
  NotificationsBloc() : super(3);
  void markRead() => emit(0);
}

class SupportTicketsBloc extends Cubit<List<SupportTicket>> {
  SupportTicketsBloc(CustomerRepository r) : super(const []) {
    r.tickets().then(emit);
  }
  void create(String subject) => emit([
    ...state,
    SupportTicket('T-${1000 + state.length}', subject, 'Open'),
  ]);
}
