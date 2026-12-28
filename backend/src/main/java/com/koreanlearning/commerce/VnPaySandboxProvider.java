package com.koreanlearning.commerce;

import static com.koreanlearning.commerce.CommerceDtos.*;

import com.fasterxml.jackson.databind.JsonNode;
import com.koreanlearning.common.ApiFailure;
import java.net.URI;
import java.time.Clock;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

final class VnPaySandboxProvider implements PaymentProvider {
    private static final java.util.Set<String> SANDBOX_HOSTS=java.util.Set.of("sandbox.vnpayment.vn","sandbox.vnpaytest.vn");
    private final JdbcClient jdbc;
    private final RestClient client;
    private final Clock clock;
    private final VnPayProtocol protocol;
    private final String merchant;
    private final URI pay, query, returned, learner;
    private final String mobileScheme;
    private final String serverIp;

    record Callback(UUID orderId, String eventId, String reference, long amount, Status status) {}
    private record Checkout(String merchant,String reference,String date,ReturnChannel returnChannel) {}

    VnPaySandboxProvider(JdbcClient jdbc, RestClient client, Clock clock, String merchant, String secret,
                         String pay, String query, String returned, String ipn, String learner, String serverIp) {
        this(jdbc,client,clock,merchant,secret,pay,query,returned,ipn,learner,"hochan",serverIp);
    }

    VnPaySandboxProvider(JdbcClient jdbc, RestClient client, Clock clock, String merchant, String secret,
                         String pay, String query, String returned, String ipn, String learner,
                         String mobileScheme, String serverIp) {
        this.jdbc=jdbc;
        this.client=client;
        this.clock=clock;
        if (!merchant.matches("[A-Za-z0-9]{8}")) throw new IllegalStateException("Configure VNPAY_TMN_CODE for Sandbox.");
        if (mobileScheme==null || !mobileScheme.matches("[a-z][a-z0-9+.-]{1,30}")) {
            throw new IllegalStateException("Configure a valid LEARNER_MOBILE_RETURN_SCHEME.");
        }
        this.merchant=merchant;
        this.protocol=new VnPayProtocol(secret);
        this.pay=sandbox(pay,"/paymentv2/vpcpay.html");
        this.query=sandbox(query,"/merchant_webapi/api/transaction");
        this.returned=callbackUri(returned,VnPayProtocol.RETURN_PATH);
        if (!ipn.isBlank()) callbackUri(ipn,VnPayProtocol.IPN_PATH);
        this.learner=callbackUri(learner,"/");
        this.mobileScheme=mobileScheme;
        this.serverIp=serverIp;
    }

    @Override public String name() { return VnPayProtocol.NAME; }

    @Override public void begin(Order order, String clientIp) {
        begin(order,clientIp,ReturnChannel.WEB);
    }

    @Override public void begin(Order order, String clientIp, ReturnChannel channel) {
        if (!"VND".equals(order.currency())) throw CommerceErrors.invalid("VNPay Sandbox chỉ hỗ trợ VND.");
        URI url=protocol.checkout(pay,merchant,order.id(),order.amountMinor(),returned,clientIp,order.createdAt());
        ReturnChannel target=channel==null ? ReturnChannel.WEB : channel;
        jdbc.sql("""
                INSERT INTO vnpay_checkouts(order_id,merchant_code,transaction_ref,transaction_date,checkout_url,return_channel)
                VALUES (:id,:merchant,:ref,:date,:url,:channel)
                """).param("id",order.id()).param("merchant",merchant).param("ref",VnPayProtocol.ref(order.id()))
                .param("date",VnPayProtocol.date(order.createdAt())).param("url",url.toString())
                .param("channel",target.name()).update();
    }

    @Override public Confirmation verify(Order order) {
        return query(order,null);
    }

    Confirmation query(Order order, String callbackReference) {
        var state=checkout(order.id());
        priorMerchant(state);
        var now=OffsetDateTime.ofInstant(clock.instant(),ZoneOffset.UTC);
        if (callbackReference != null) {
            jdbc.sql("UPDATE vnpay_checkouts SET checked_at=:now WHERE order_id=:id")
                    .param("id",order.id()).param("now",now).update();
        } else if (jdbc.sql("""
                UPDATE vnpay_checkouts SET checked_at=:now WHERE order_id=:id
                  AND (checked_at IS NULL OR checked_at<:threshold)
                """).param("id",order.id()).param("now",now)
                .param("threshold",now.minusSeconds(10)).update()==0) {
            // Throttle owner polling in PostgreSQL so parallel browser tabs do not amplify external requests.
            return observed(order,"",Status.PENDING);
        }
        JsonNode response;
        try {
            response=client.post().uri(query).contentType(MediaType.APPLICATION_JSON)
                    .body(protocol.query(merchant,state.reference(),state.date(),serverIp,clock.instant()))
                    .retrieve().body(JsonNode.class);
        } catch (RestClientException error) { throw unavailable(); }
        return queryResult(order,response,callbackReference);
    }

    boolean isExpired(Order order) {
        return clock.instant().isAfter(order.createdAt().plusSeconds(960));
    }

    java.util.List<UUID> expiring() {
        return jdbc.sql("""
                SELECT o.id FROM orders o JOIN vnpay_checkouts v ON v.order_id=o.id
                WHERE o.provider=:provider AND o.status='PENDING' AND v.merchant_code=:merchant
                  AND o.created_at<:cutoff
                ORDER BY o.created_at LIMIT 20
                """).param("provider",VnPayProtocol.NAME).param("merchant",merchant)
                .param("cutoff",OffsetDateTime.ofInstant(clock.instant().minusSeconds(960),ZoneOffset.UTC))
                .query(UUID.class).list();
    }

    Confirmation queryResult(Order order, JsonNode response, String callbackReference) {
        if (response == null) throw unavailable();
        String outcome=response.path("vnp_ResponseCode").asText();
        // A missing gateway transaction is expected while the learner is still on the checkout page.
        if ("91".equals(outcome) || "94".equals(outcome)) {
            return observed(order,"",isExpired(order) ? Status.EXPIRED : Status.PENDING);
        }
        if ("99".equals(outcome) && order.status()==Status.PENDING && isExpired(order)) {
            return observed(order,"",Status.EXPIRED);
        }
        if (!"00".equals(outcome) || !protocol.verifiedQuery(response)) throw unavailable();
        String command=response.path("vnp_Command").asText("");
        if ((!command.isEmpty() && !"querydr".equals(command)) || !merchant.equals(response.path("vnp_TmnCode").asText())
                || !VnPayProtocol.ref(order.id()).equalsIgnoreCase(response.path("vnp_TxnRef").asText())) {
            throw CommerceErrors.changed("Mã giao dịch VNPay không khớp đơn hàng.");
        }
        String type=response.path("vnp_TransactionType").asText();
        String status=response.path("vnp_TransactionStatus").asText();
        String reference=response.path("vnp_TransactionNo").asText();
        if ("01".equals(status) || "05".equals(status) || "06".equals(status) || "03".equals(type)) {
            return observed(order,"",Status.PENDING);
        }
        requireAmount(order,response.path("vnp_Amount").asText());
        if (!"00".equals(status)) {
            return observed(order,"","02".equals(status) ? Status.FAILED : Status.PENDING);
        }
        if (!validReference(reference) || (callbackReference!=null && !callbackReference.equals(reference))) {
            throw CommerceErrors.changed("Số giao dịch VNPay không khớp.");
        }
        return observed(order,reference,switch(type) {
            case "01" -> Status.PAID;
            case "02" -> Status.REFUNDED;
            default -> Status.PENDING;
        });
    }

    Callback callback(Map<String,String[]> raw) {
        var fields=protocol.verifyCallback(raw);
        if (!merchant.equals(fields.get("vnp_TmnCode"))) throw CommerceErrors.signature();
        String ref=fields.getOrDefault("vnp_TxnRef","");
        if (!ref.matches("[0-9a-fA-F]{32}")) throw CommerceErrors.missing();
        UUID order=UUID.fromString(ref.replaceFirst("^(........)(....)(....)(....)(............)$","$1-$2-$3-$4-$5"));
        String amount=fields.getOrDefault("vnp_Amount","");
        if (!amount.matches("[0-9]{1,12}")) throw invalidAmount();
        String response=fields.getOrDefault("vnp_ResponseCode","");
        String status=fields.getOrDefault("vnp_TransactionStatus","");
        if (!response.matches("[0-9]{2}") || !status.matches("[0-9]{2}")) throw CommerceErrors.signature();
        String txn=fields.getOrDefault("vnp_TransactionNo","");
        if (fields.containsKey("vnp_CurrCode") && !"VND".equals(fields.get("vnp_CurrCode"))) throw invalidAmount();
        Status outcome=Status.PENDING;
        String transactionType=fields.getOrDefault("vnp_TransactionType","01");
        if (txn.length()>15 || !txn.matches("[0-9]*") || !transactionType.matches("[0-9]{2}")) {
            throw CommerceErrors.signature();
        }
        if ("00".equals(response) && "00".equals(status) && "01".equals(transactionType)) {
            if (!validReference(txn) || !fields.getOrDefault("vnp_PayDate","").matches("[0-9]{14}")) {
                throw CommerceErrors.signature();
            }
            outcome=Status.PAID;
        } else if ("24".equals(response)) {
            outcome=Status.CANCELED;
        } else if ("02".equals(status)) {
            outcome=Status.FAILED;
        }
        return new Callback(order,ref.toLowerCase(Locale.ROOT)+":"+transactionType+":"+response+":"+status+":"+txn,txn,Long.parseLong(amount),outcome);
    }

    Confirmation callbackResult(Order order, Callback value) {
        priorMerchant(checkout(order.id()));
        requireAmount(order,Long.toString(value.amount()));
        return observed(order,value.reference(),value.status());
    }

    URI learnerOrder(UUID id) {
        return URI.create(learner.toString().replaceAll("/+$","") + "/#/purchases/" + id);
    }

    boolean isMobileReturn(UUID order) {
        return checkout(order).returnChannel()==ReturnChannel.MOBILE;
    }

    String mobileReturnHtml(UUID orderId, Status status) {
        String appUrl=mobileScheme+"://app/purchases/"+orderId;
        String intentUrl="intent://app/purchases/"+orderId+"#Intent;scheme="+mobileScheme+";package=com.koreanlearning.learner;end";
        String title=switch(status) {
            case PAID -> "Thanh toán thành công";
            case CANCELED -> "Đã hủy thanh toán";
            case FAILED -> "Thanh toán chưa thành công";
            default -> "Đang xác nhận giao dịch";
        };
        String subtitle=switch(status) {
            case PAID -> "Đang chuyển bạn quay lại ứng dụng Học Hàn để mở bộ thẻ...";
            case CANCELED, FAILED -> "Hãy quay lại ứng dụng Học Hàn để kiểm tra đơn hoặc thử lại.";
            default -> "Hãy quay lại ứng dụng Học Hàn để cập nhật trạng thái đơn.";
        };
        String badge=status==Status.PAID ? "✓" : (status==Status.CANCELED || status==Status.FAILED ? "!" : "…");
        String accent=status==Status.PAID ? "#15803D" : (status==Status.CANCELED || status==Status.FAILED ? "#B91C1C" : "#1D4ED8");
        return """
                <!doctype html>
                <html lang="vi">
                <head>
                  <meta charset="utf-8">
                  <meta name="viewport" content="width=device-width,initial-scale=1">
                  <title>%s - Học Hàn</title>
                  <style>
                    body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;padding:24px;
                      background:#F8FAFC;color:#0F172A;font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;}
                    .card{max-width:420px;width:100%%;background:#FFF;border-radius:20px;padding:32px 24px;text-align:center;
                      box-shadow:0 12px 32px rgba(15,23,42,.08);}
                    .badge{width:56px;height:56px;margin:0 auto 16px;border-radius:28px;display:flex;align-items:center;
                      justify-content:center;font-size:28px;font-weight:700;color:#FFF;background:%s;}
                    h1{margin:0 0 8px;font-size:22px;}
                    p{margin:0 0 24px;color:#475569;line-height:1.5;font-size:15px;}
                    .btn{display:inline-block;padding:14px 24px;border-radius:12px;background:#1E293B;color:#FFF;
                      text-decoration:none;font-weight:600;font-size:15px;}
                  </style>
                </head>
                <body>
                  <main class="card">
                    <div class="badge">%s</div>
                    <h1>%s</h1>
                    <p>%s</p>
                    <a id="open-app" class="btn" href="%s">Quay lại ứng dụng Học Hàn</a>
                  </main>
                  <script>
                    (function(){
                      var appUrl="%s";
                      var intentUrl="%s";
                      var isAndroid=/Android/i.test(navigator.userAgent||"");
                      var target=isAndroid?intentUrl:appUrl;
                      var link=document.getElementById("open-app");
                      if(link) link.setAttribute("href",target);
                      setTimeout(function(){ window.location.replace(target); },120);
                    })();
                  </script>
                </body>
                </html>
                """.formatted(title,accent,badge,title,subtitle,appUrl,appUrl,intentUrl);
    }

    private Checkout checkout(UUID order) {
        return jdbc.sql("SELECT merchant_code,transaction_ref,transaction_date,return_channel FROM vnpay_checkouts WHERE order_id=:id")
                .param("id",order).query((rs,n)->new Checkout(rs.getString(1),rs.getString(2),rs.getString(3),
                        ReturnChannel.valueOf(rs.getString(4))))
                .optional().orElseThrow(CommerceErrors::missing);
    }

    private void priorMerchant(Checkout state) {
        if (!state.merchant().equals(merchant)) throw CommerceErrors.changed("Đơn được tạo bằng cấu hình VNPay khác.");
    }

    private static Confirmation observed(Order order,String reference,Status status) {
        return new Confirmation(order.id(),order.userId(),order.productId(),reference,order.amountMinor(),order.currency(),status);
    }

    private static boolean validReference(String value) {
        return value.matches("[0-9]{1,15}") && Long.parseLong(value)>0;
    }

    private static void requireAmount(Order order, String amount) {
        if (!amount.matches("[0-9]{1,12}") || !"VND".equals(order.currency())
                || Long.parseLong(amount)!=Long.parseLong(VnPayProtocol.scaled(order.amountMinor()))) throw invalidAmount();
    }

    static ApiFailure invalidAmount() {
        return new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY,"VNPAY_AMOUNT","Số tiền VNPay không khớp đơn hàng.");
    }

    private static ApiFailure unavailable() {
        return new ApiFailure(HttpStatus.BAD_GATEWAY,"VNPAY_UNAVAILABLE","VNPay Sandbox chưa xác nhận giao dịch. Hãy thử cập nhật lại.");
    }

    private static URI sandbox(String url,String path) {
        var uri=URI.create(url);
        if (!"https".equals(uri.getScheme()) || uri.getHost()==null || !SANDBOX_HOSTS.contains(uri.getHost()) || uri.getPort()!=-1
                || !path.equals(uri.getPath()) || uri.getRawQuery()!=null || uri.getFragment()!=null || uri.getUserInfo()!=null) {
            throw new IllegalStateException("Use the official HTTPS VNPay Sandbox endpoint.");
        }
        return uri;
    }

    private static URI callbackUri(String url,String path) {
        var uri=URI.create(url);
        String host=uri.getHost();
        boolean loopback="localhost".equals(host) || "127.0.0.1".equals(host) || "[::1]".equals(host);
        if (host==null || (!"https".equals(uri.getScheme()) && !(loopback && "http".equals(uri.getScheme())))
                || uri.getRawQuery()!=null || uri.getFragment()!=null || uri.getUserInfo()!=null
                || !(path.equals(uri.getPath()) || ("/".equals(path) && uri.getPath().isEmpty()))) {
            throw new IllegalStateException("Configure an HTTPS callback, or HTTP localhost for development: "+path);
        }
        return uri;
    }
}
