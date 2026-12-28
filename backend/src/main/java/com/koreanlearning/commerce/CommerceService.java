package com.koreanlearning.commerce;

import static com.koreanlearning.commerce.CommerceDtos.*;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.koreanlearning.admin.AdminAudit;
import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.common.Page;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserAccount;
import com.koreanlearning.user.UserService;
import jakarta.validation.Validator;
import java.io.IOException;
import java.net.URI;
import java.util.Map;
import java.util.List;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;

@Service
class CommerceService {
    private static final Logger LOG=LoggerFactory.getLogger(CommerceService.class);
    private final CommerceRepository repo;
    private final PaymentProvider provider;
    private final PaymentSignature signature;
    private final UserService users;
    private final ObjectMapper json;
    private final Validator validator;
    private final AdminAudit audit;
    private final TransactionTemplate transactions;

    CommerceService(CommerceRepository repo, PaymentProvider provider, PaymentSignature signature, UserService users,
                    ObjectMapper json, Validator validator, AdminAudit audit, TransactionTemplate transactions) {
        this.repo=repo;
        this.provider=provider;
        this.signature=signature;
        this.users=users;
        this.json=json;
        this.validator=validator;
        this.audit=audit;
        this.transactions=transactions;
    }

    Page<Product> products(FirebaseIdentity identity, UUID deck, boolean staff, int page, int size) {
        var user=staff ? admin(identity) : users.active(identity);
        return repo.products(user.id(),deck,provider.name(),enabled(),staff,page,size);
    }

    @Transactional
    Product saveProduct(FirebaseIdentity identity, UUID id, ProductWrite input) {
        UUID actor=admin(identity).id();
        if (!repo.paidSharedDeck(input.deckId())) {
            throw CommerceErrors.invalid("Chọn một bộ thẻ chung có quyền truy cập trả phí.");
        }
        if (input.name().isBlank()) throw CommerceErrors.invalid("Tên sản phẩm không được để trống.");
        String currency=input.currency();
        if (!"VND".equals(currency)) throw CommerceErrors.invalid("Giai đoạn 5 chỉ sử dụng VND.");
        String action="CREATE_PRODUCT";
        if (id == null) {
            id=repo.createProduct(input,currency);
        } else {
            var before=repo.product(actor,id,provider.name(),enabled(),true).orElseThrow(CommerceErrors::missing).product();
            if (!before.deckId().equals(input.deckId())) throw CommerceErrors.invalid("Sản phẩm đã có bộ thẻ cố định.");
            if (input.version() == null || input.version() != before.version()) {
                throw CommerceErrors.changed("Sản phẩm đã được cập nhật. Hãy tải lại.");
            }
            repo.updateProduct(id,input,currency);
            action="UPDATE_PRODUCT";
        }
        repo.saveProviderMapping(id,provider.name(),input.providerProductId());
        audit.recordCommerce(actor,action,"PRODUCT",id);
        return repo.product(actor,id,provider.name(),enabled(),false).orElseThrow().product();
    }

    @Transactional
    Order order(FirebaseIdentity identity, NewOrder input, String clientIp) {
        UUID user=users.active(identity).id();
        if (!enabled()) throw CommerceErrors.disabled();
        repo.lockUser(user);
        var previous=repo.orderForRequest(user,input.requestId());
        if (previous.isPresent()) {
            var state=byId(previous.get(),user,false);
            if (!state.productId().equals(input.productId())) throw CommerceErrors.changed("Mã yêu cầu đã dùng cho sản phẩm khác.");
            return state;
        }
        var row=repo.product(user,input.productId(),provider.name(),enabled(),true).orElseThrow(CommerceErrors::missing);
        if (!row.product().checkoutAvailable()) throw CommerceErrors.invalid("Bộ thẻ chưa mở bán.");
        if (row.product().purchased()) throw CommerceErrors.changed("Bạn đã mua bộ thẻ này.");

        var pending=repo.pending(user,input.productId(),provider.name());
        if (pending.isPresent()) {
            var held=byId(pending.get(),user,true);
            var existing=mockEnabled() ? refresh(held) : held;
            if (provider instanceof VnPaySandboxProvider vnp && existing.status()==Status.PENDING && vnp.isExpired(existing)) {
                repo.orderStatus(existing.id(),Status.EXPIRED);
                existing=byId(existing.id(),user,false);
            }
            if (existing.status() == Status.PENDING || existing.status() == Status.PAID) {
                repo.recordRequest(user,input.requestId(),input.productId(),existing.id());
                return existing;
            }
        }

        UUID id=repo.createOrder(user,row.product(),provider.name());
        var created=byId(id,user,false);
        provider.begin(created,clientIp,input.channel());
        repo.recordRequest(user,input.requestId(),input.productId(),id);
        return byId(id,user,false);
    }

    Order details(FirebaseIdentity identity, UUID id) {
        return byId(id,users.active(identity).id(),false);
    }

    Page<Order> orders(FirebaseIdentity identity, boolean staff, Status status, int page, int size) {
        UUID user=staff ? admin(identity).id() : users.active(identity).id();
        return repo.orders(staff ? null : user,status,page,size,provider.name());
    }

    Order verify(FirebaseIdentity identity, UUID id) {
        return verifyOwned(users.active(identity).id(),id);
    }

    private Order verifyOwned(UUID user, UUID id) {
        var snapshot=byId(id,user,false);
        assertProvider(snapshot);
        if (mockEnabled()) return transactions.execute(tx -> refresh(byId(id,user,true)));
        if (snapshot.status()!=Status.PENDING && snapshot.status()!=Status.PAID) return snapshot;
        var observed=provider.verify(snapshot);
        return transactions.execute(tx -> apply(byId(id,user,true),observed));
    }

    Order verifyVnPayAdmin(FirebaseIdentity identity, UUID id) {
        admin(identity);
        var snapshot=byId(id,null,false);
        vnpay();
        return verifyOwned(snapshot.userId(),id);
    }

    @Transactional
    Order checkout(FirebaseIdentity identity, UUID id, DemoPayment input) {
        var mock=mock();
        var order=refresh(byId(id,users.active(identity).id(),true));
        assertProvider(order);
        if (order.status() == Status.EXPIRED) return order;
        mock.setOutcome(order,Status.valueOf(input.outcome().name()));
        return refresh(order);
    }

    @Transactional
    Order refund(FirebaseIdentity identity, UUID id) {
        UUID actor=admin(identity).id();
        var mock=mock();
        var order=refresh(byId(id,null,true));
        assertProvider(order);
        if (order.status() == Status.REFUNDED) return order;
        if (order.status() != Status.PAID) throw CommerceErrors.changed("Chỉ đơn đã thanh toán mới có thể hoàn tiền.");
        mock.setOutcome(order,Status.REFUNDED);
        var updated=refresh(order);
        audit.recordCommerce(actor,"REFUND_MOCK_ORDER","ORDER",id);
        return updated;
    }

    @Transactional
    Order webhook(String source, byte[] bytes, String timestamp, String supplied) {
        if (!mockEnabled() || !"mock".equals(source)) throw CommerceErrors.missing();
        if (bytes.length == 0 || bytes.length > 4096) throw CommerceErrors.invalid("Sự kiện thanh toán không hợp lệ.");
        signature.verify(bytes,timestamp,supplied);
        ProviderEvent event;
        try { event=json.readValue(bytes,ProviderEvent.class); }
        catch (IOException error) { throw CommerceErrors.invalid("Sự kiện thanh toán không hợp lệ."); }
        if (event == null || !validator.validate(event).isEmpty()) throw CommerceErrors.invalid("Thiếu thông tin sự kiện thanh toán.");
        var order=byId(event.orderId(),null,true);
        assertProvider(order);
        return repo.applyEvent(provider.name(),event.eventId(),order.id()) ? refresh(order) : order;
    }

    RestoreResult restore(FirebaseIdentity identity) {
        UUID user=users.active(identity).id();
        if (!enabled()) throw CommerceErrors.disabled();
        var ids=repo.restoreIds(user,provider.name());
        for (UUID id : ids) verifyOwned(user,id);
        return new RestoreResult(ids.size(),repo.activeCount(user));
    }

    Page<Entitlement> entitlements(FirebaseIdentity id, int page, int size) {
        return repo.entitlements(users.active(id).id(),page,size);
    }

    List<Revenue> revenue(FirebaseIdentity id) {
        admin(id);
        return repo.revenue();
    }

    @Scheduled(fixedDelayString="${app.commerce.reconcile-ms:60000}")
    void expireCheckout() {
        if (provider instanceof MockPaymentProvider mock) {
            for (UUID id : mock.expiring()) {
                try { transactions.executeWithoutResult(tx -> refresh(byId(id,null,true))); }
                catch (RuntimeException error) { LOG.warn("Payment reconciliation failed for order {} ({})",id,error.getClass().getSimpleName()); }
            }
            return;
        }
        if (provider instanceof VnPaySandboxProvider vnp) {
            for (UUID id : vnp.expiring()) {
                try {
                    var snapshot=byId(id,null,false);
                    verifyOwned(snapshot.userId(),id);
                } catch (RuntimeException error) {
                    LOG.warn("VNPay reconciliation failed for order {} ({})",id,error.getClass().getSimpleName());
                }
            }
        }
    }

    private Order refresh(Order order) {
        assertProvider(order);
        return apply(order,provider.verify(order));
    }

    private Order apply(Order order, PaymentProvider.Confirmation result) {
        assertProvider(order);
        if (!order.id().equals(result.orderId()) || !order.userId().equals(result.userId())
                || !order.productId().equals(result.productId()) || order.amountMinor()!=result.amountMinor()
                || !order.currency().equals(result.currency())) {
            throw CommerceErrors.changed("Thông tin giao dịch không khớp đơn hàng.");
        }
        if (order.status()==Status.REFUNDED || result.status()==Status.PENDING
                || (order.status()!=Status.PENDING && order.status()!=Status.PAID)) return order;
        if (order.status()==Status.PAID && result.status()!=Status.PAID && result.status()!=Status.REFUNDED) return order;

        if (result.status()==Status.PAID || result.status()==Status.REFUNDED) {
            var existing=result.status()==Status.REFUNDED && provider instanceof VnPaySandboxProvider
                    ? repo.paymentForOrder(order.id()) : repo.payment(provider.name(),result.reference());
            existing.ifPresent(payment -> {
                if (!order.id().equals(payment.orderId()) || order.amountMinor()!=payment.amount()
                        || !order.currency().equals(payment.currency())) {
                    throw CommerceErrors.changed("Thông tin xác minh không khớp giao dịch đã lưu.");
                }
            });
            if (existing.isPresent() && existing.get().status()==Status.REFUNDED && result.status()==Status.PAID) return order;
            UUID payment=existing.map(CommerceRepository.Payment::id)
                    .orElseGet(() -> repo.payment(order,result.reference(),result.status()==Status.REFUNDED));
            if (result.status()==Status.PAID) repo.grant(order,payment);
            else repo.refund(payment);
        }
        if (order.status()!=result.status()) repo.orderStatus(order.id(),result.status());
        return byId(order.id(),order.userId(),false);
    }

    private Order byId(UUID id, UUID user, boolean lock) {
        return repo.order(id,user,lock,provider.name()).orElseThrow(CommerceErrors::missing);
    }

    private UserAccount admin(FirebaseIdentity identity) {
        var actor=users.requireStaff(identity);
        if (actor.role()!=UserAccount.Role.ADMIN) throw ApiFailure.forbidden();
        return actor;
    }

    private boolean enabled() { return !"OFF".equals(provider.name()); }
    private boolean mockEnabled() { return provider instanceof MockPaymentProvider; }
    private MockPaymentProvider mock() {
        if (provider instanceof MockPaymentProvider active) return active;
        throw CommerceErrors.disabled();
    }

    private void assertProvider(Order order) {
        if (!enabled() || !order.provider().equals(provider.name())) throw CommerceErrors.disabled();
    }

    record VnPayAck(String RspCode, String Message) {}

    VnPayAck vnpayIpn(Map<String,String[]> parameters) {
        try {
            var vnp=vnpay();
            var callback=vnp.callback(parameters);
            return transactions.execute(tx -> {
                var order=byId(callback.orderId(),null,true);
                assertProvider(order);
                var confirmed=vnp.callbackResult(order,callback);
                if (!repo.applyEvent(provider.name(),callback.eventId(),order.id())
                        || (order.status()!=Status.PENDING && order.status()==confirmed.status())) {
                    return new VnPayAck("02","Order already confirmed");
                }
                apply(order,confirmed);
                return new VnPayAck("00","Confirm Success");
            });
        } catch (ApiFailure error) {
            return switch(error.code()) {
                case "PAYMENT_SIGNATURE" -> new VnPayAck("97","Invalid Signature");
                case "COMMERCE_NOT_FOUND","PAYMENT_DISABLED" -> new VnPayAck("01","Order not found");
                case "VNPAY_AMOUNT" -> new VnPayAck("04","Invalid Amount");
                default -> new VnPayAck("99","Unable to confirm order");
            };
        } catch (RuntimeException error) {
            LOG.warn("VNPay IPN could not be processed ({})",error.getClass().getSimpleName());
            return new VnPayAck("99","Unable to confirm order");
        }
    }

    record VnPayReturnResult(URI location, String html) {}

    VnPayReturnResult vnpayReturn(Map<String,String[]> parameters) {
        var vnp=vnpay();
        var callback=vnp.callback(parameters);
        var order=byId(callback.orderId(),null,false);
        assertProvider(order);
        var confirmed=vnp.callbackResult(order,callback);
        if (order.status()==Status.PENDING && callback.status()==Status.PAID) {
            try {
                var checked=vnp.query(order,callback.reference());
                transactions.executeWithoutResult(tx -> apply(byId(order.id(),order.userId(),true),checked));
            } catch (ApiFailure error) {
                if (!error.code().equals("VNPAY_UNAVAILABLE")) throw error;
                LOG.warn("VNPay QueryDr unavailable for order {}; confirming from verified signed return callback",order.id());
                transactions.executeWithoutResult(tx -> {
                    var locked=byId(order.id(),order.userId(),true);
                    if (locked.status()==Status.PENDING && repo.applyEvent(provider.name(),callback.eventId(),locked.id())) {
                        apply(locked,confirmed);
                    }
                });
            }
        } else if (order.status()==Status.PENDING
                && (callback.status()==Status.CANCELED || callback.status()==Status.FAILED)) {
            transactions.executeWithoutResult(tx -> {
                var locked=byId(order.id(),order.userId(),true);
                if (locked.status()==Status.PENDING) apply(locked,confirmed);
            });
        }
        var latest=byId(order.id(),order.userId(),false);
        if (vnp.isMobileReturn(order.id())) {
            return new VnPayReturnResult(null,vnp.mobileReturnHtml(order.id(),latest.status()));
        }
        return new VnPayReturnResult(vnp.learnerOrder(order.id()),null);
    }

    private VnPaySandboxProvider vnpay() {
        if (provider instanceof VnPaySandboxProvider active) return active;
        throw CommerceErrors.disabled();
    }
}
