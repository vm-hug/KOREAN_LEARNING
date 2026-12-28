package com.koreanlearning.commerce;

import com.fasterxml.jackson.databind.JsonNode;
import java.net.URI;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.time.Instant;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.UUID;
import java.util.stream.Collectors;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;

final class VnPayProtocol {
    static final String NAME="VNPAY_SANDBOX";
    static final String VERSION="2.1.0";
    static final String IPN_PATH="/api/v1/webhooks/payments/vnpay";
    static final String RETURN_PATH="/api/v1/payments/vnpay/return";
    private static final DateTimeFormatter TIME=DateTimeFormatter.ofPattern("yyyyMMddHHmmss")
            .withZone(ZoneId.of("Asia/Ho_Chi_Minh"));
    private static final List<String> QUERY_REQUEST=List.of("vnp_RequestId","vnp_Version","vnp_Command","vnp_TmnCode",
            "vnp_TxnRef","vnp_TransactionDate","vnp_CreateDate","vnp_IpAddr","vnp_OrderInfo");
    private static final List<String> QUERY_RESPONSE=List.of("vnp_ResponseId","vnp_Command","vnp_ResponseCode",
            "vnp_Message","vnp_TmnCode","vnp_TxnRef","vnp_Amount","vnp_BankCode","vnp_PayDate",
            "vnp_TransactionNo","vnp_TransactionType","vnp_TransactionStatus","vnp_OrderInfo");
    private final SecretKeySpec key;

    VnPayProtocol(String secret) {
        if (secret.length()<16) throw new IllegalStateException("Configure VNPAY_HASH_SECRET for Sandbox.");
        key=new SecretKeySpec(secret.getBytes(StandardCharsets.UTF_8),"HmacSHA512");
    }

    URI checkout(URI base, String merchant, UUID order, long amount, URI returnUrl, String ip, Instant created) {
        var fields=Map.ofEntries(
                Map.entry("vnp_Version",VERSION),Map.entry("vnp_Command","pay"),Map.entry("vnp_TmnCode",merchant),
                Map.entry("vnp_Amount",scaled(amount)),Map.entry("vnp_CurrCode","VND"),Map.entry("vnp_TxnRef",ref(order)),
                Map.entry("vnp_OrderInfo","Thanh toan don hang "+ref(order)),Map.entry("vnp_OrderType","other"),
                Map.entry("vnp_Locale","vn"),Map.entry("vnp_ReturnUrl",returnUrl.toString()),Map.entry("vnp_IpAddr",ipAddress(ip)),
                Map.entry("vnp_CreateDate",date(created)),Map.entry("vnp_ExpireDate",date(created.plusSeconds(900))));
        String data=canonical(fields);
        return URI.create(base+"?"+data+"&vnp_SecureHash="+sign(data));
    }

    Map<String,String> query(String merchant, String reference, String originalDate, String serverIp, Instant now) {
        var fields=new TreeMap<String,String>(Map.ofEntries(
                Map.entry("vnp_RequestId",ref(UUID.randomUUID())),Map.entry("vnp_Version",VERSION),Map.entry("vnp_Command","querydr"),
                Map.entry("vnp_TmnCode",merchant),Map.entry("vnp_TxnRef",reference),Map.entry("vnp_TransactionDate",originalDate),
                Map.entry("vnp_CreateDate",date(now)),Map.entry("vnp_IpAddr",ipAddress(serverIp)),
                Map.entry("vnp_OrderInfo","Truy van don hang "+reference)));
        fields.put("vnp_SecureHash",sign(String.join("|",QUERY_REQUEST.stream().map(fields::get).toList())));
        return fields;
    }

    Map<String,String> verifyCallback(Map<String,String[]> parameters) {
        var fields=new TreeMap<String,String>();
        int length=0;
        for (var entry : parameters.entrySet()) {
            if (!entry.getKey().matches("vnp_[A-Za-z0-9_]{1,40}") || entry.getValue().length!=1
                    || entry.getValue()[0].length()>1024) throw CommerceErrors.signature();
            length+=entry.getKey().length()+entry.getValue()[0].length();
            if (length>4096) throw CommerceErrors.signature();
            fields.put(entry.getKey(),entry.getValue()[0]);
        }
        String signature=fields.remove("vnp_SecureHash");
        fields.remove("vnp_SecureHashType");
        if (!matches(canonical(fields),signature)) throw CommerceErrors.signature();
        return Map.copyOf(fields);
    }

    boolean verifiedQuery(JsonNode response) {
        String fields=String.join("|",QUERY_RESPONSE.stream().map(name -> response.path(name).asText("")).toList());
        String signature=response.path("vnp_SecureHash").asText("");
        String promo=response.path("vnp_PromotionCode").asText("");
        String discount=response.path("vnp_PromotionAmount").asText("");
        return matches(fields+"|"+promo+"|"+discount,signature)
                || (promo.isEmpty() && discount.isEmpty() && matches(fields,signature));
    }

    String sign(String data) {
        try {
            Mac mac=Mac.getInstance("HmacSHA512");
            mac.init(key);
            return HexFormat.of().formatHex(mac.doFinal(data.getBytes(StandardCharsets.UTF_8)));
        } catch (GeneralSecurityException error) { throw new IllegalStateException("VNPay signature unavailable",error); }
    }

    private boolean matches(String data,String signature) {
        return signature!=null && signature.matches("[a-fA-F0-9]{128}") && MessageDigest.isEqual(
                HexFormat.of().parseHex(signature),HexFormat.of().parseHex(sign(data)));
    }

    static String canonical(Map<String,String> fields) {
        return new TreeMap<>(fields).entrySet().stream().filter(item -> !item.getValue().isEmpty())
                .map(item -> encode(item.getKey())+"="+encode(item.getValue())).collect(Collectors.joining("&"));
    }

    private static String encode(String value) { return URLEncoder.encode(value,StandardCharsets.UTF_8); }
    static String ref(UUID order) { return order.toString().replace("-",""); }
    static String date(Instant value) { return TIME.format(value); }
    static String scaled(long amount) { return Long.toString(Math.multiplyExact(amount,100)); }
    private static String ipAddress(String value) {
        if (value == null || "0:0:0:0:0:0:0:1".equals(value) || "::1".equals(value)) return "127.0.0.1";
        return value.length()>=7 && value.length()<=15 && value.matches("[0-9.]+")
                ? value : "127.0.0.1";
    }
}
