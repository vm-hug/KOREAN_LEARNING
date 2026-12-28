package com.koreanlearning.commerce;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.method;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.requestTo;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withSuccess;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.google.firebase.FirebaseApp;
import com.google.firebase.auth.FirebaseAuth;
import com.google.firebase.auth.FirebaseToken;
import java.net.URI;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Primary;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.test.web.client.match.MockRestRequestMatchers;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.web.client.RestClient;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Testcontainers
class VnPaySandboxApiTest {
    private static final String KEY="integration-only-vnpay-secret-012345";
    private static final String MERCHANT="PAYTEST1";
    private static final String QUERY="https://sandbox.vnpayment.vn/merchant_webapi/api/transaction";
    private static final String RETURN="/api/v1/payments/vnpay/return";
    private static final String IPN="/api/v1/webhooks/payments/vnpay";
    private static final String BUYER="vnpay-test-buyer";

    @Container
    static final PostgreSQLContainer<?> DB=new PostgreSQLContainer<>("postgres:16-alpine");

    @DynamicPropertySource static void data(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url",DB::getJdbcUrl);
        registry.add("spring.datasource.username",DB::getUsername);
        registry.add("spring.datasource.password",DB::getPassword);
    }

    @TestConfiguration
    static class Sandbox {
        @Bean VnHttp vnHttp() {
            var http=RestClient.builder();
            var server=MockRestServiceServer.bindTo(http).build();
            return new VnHttp(http.build(),server);
        }

        @Bean @Primary PaymentProvider vnpay(JdbcClient jdbc, VnHttp http, Clock clock) {
            return new VnPaySandboxProvider(jdbc,http.client(),clock,MERCHANT,KEY,
                    "https://sandbox.vnpayment.vn/paymentv2/vpcpay.html",QUERY,
                    "http://localhost:8080"+RETURN,"","http://localhost:5173","127.0.0.1");
        }
    }

    record VnHttp(RestClient client, MockRestServiceServer server) {}

    @MockitoBean FirebaseApp firebaseApp;
    @MockitoBean FirebaseAuth auth;
    @Autowired MockMvc http;
    @Autowired ObjectMapper json;
    @Autowired VnHttp vn;
    @Autowired JdbcClient jdbc;

    @BeforeEach void account() throws Exception {
        vn.server().reset();
        var firebase=mock(FirebaseToken.class);
        when(firebase.getUid()).thenReturn(BUYER);
        when(firebase.getEmail()).thenReturn(BUYER+"@example.test");
        when(firebase.isEmailVerified()).thenReturn(true);
        when(auth.verifyIdToken(BUYER,false)).thenReturn(firebase);
        read(bearer(post("/api/v1/auth/sync")));
    }

    @Test
    void checkoutSignsPriceFromDatabaseAndIpnIsExactAndIdempotent() throws Exception {
        String product="65200000-0000-4000-8000-000000000101";
        var order=create(product);
        String id=order.path("id").asText();
        var checkout=URI.create(order.path("checkoutUrl").asText());
        assertThat(checkout.getHost()).isEqualTo("sandbox.vnpayment.vn");
        var fields=fields(checkout);
        String given=fields.remove("vnp_SecureHash");
        assertThat(fields).containsEntry("vnp_Amount","4900000").containsEntry("vnp_CurrCode","VND")
                .containsEntry("vnp_ReturnUrl","http://localhost:8080"+RETURN);
        assertThat(given).isEqualTo(sign(VnPayProtocol.canonical(fields)));
        var callback=callback(id,"4900000","1123407");
        http.perform(callbackRequest(IPN,callback,"aa".repeat(64))).andExpect(status().isOk())
                .andExpect(jsonPath("$.RspCode").value("97"));
        var mismatched=callback(id,"100","1123407");
        http.perform(callbackRequest(IPN,mismatched,sign(VnPayProtocol.canonical(mismatched))))
                .andExpect(jsonPath("$.RspCode").value("04"));
        var refundForm=new LinkedHashMap<>(callback);
        refundForm.put("vnp_TransactionType","02");
        http.perform(callbackRequest(IPN,refundForm,sign(VnPayProtocol.canonical(refundForm))))
                .andExpect(jsonPath("$.RspCode").value("00"));
        assertThat(read(bearer(get("/api/v1/orders/"+id))).path("status").asText()).isEqualTo("PENDING");
        var signed=sign(VnPayProtocol.canonical(callback));
        http.perform(callbackRequest(IPN,callback,signed)).andExpect(jsonPath("$.RspCode").value("00"));
        http.perform(callbackRequest(IPN,callback,signed)).andExpect(jsonPath("$.RspCode").value("02"));
        assertThat(read(bearer(get("/api/v1/orders/"+id))).path("status").asText()).isEqualTo("PAID");
        assertThat(jdbc.sql("SELECT count(*) FROM payments WHERE order_id=:id").param("id",UUID.fromString(id))
                .query(Integer.class).single()).isEqualTo(1);
        assertThat(read(bearer(get("/api/v1/decks/65000000-0000-4000-8000-000000000101/cards"))).size()).isEqualTo(4);
    }

    @Test
    void returnChecksProviderQueryAndRedirectsWithOrderIdOnly() throws Exception {
        var order=create("65200000-0000-4000-8000-000000000102");
        String id=order.path("id").asText();
        String txn="1123408";
        var callback=callback(id,"7900000",txn);
        http.perform(callbackRequest(RETURN,callback,"aa".repeat(64))).andExpect(status().isUnauthorized());

        String reference=ref(id);
        Map<String,String> result=queryResult(reference,"7900000",txn,"01");
        vn.server().expect(requestTo(QUERY)).andExpect(method(HttpMethod.POST))
                .andExpect(MockRestRequestMatchers.jsonPath("$.vnp_TxnRef").value(reference))
                .andExpect(MockRestRequestMatchers.jsonPath("$.vnp_Command").value("querydr"))
                .andExpect(MockRestRequestMatchers.jsonPath("$.vnp_TransactionDate").value(fields(URI.create(order.path("checkoutUrl").asText())).get("vnp_CreateDate")))
                .andExpect(MockRestRequestMatchers.jsonPath("$.vnp_SecureHash").isString())
                .andRespond(withSuccess(json.writeValueAsString(result),MediaType.APPLICATION_JSON));
        http.perform(callbackRequest(RETURN,callback,sign(VnPayProtocol.canonical(callback))))
                .andExpect(status().isSeeOther()).andExpect(header().string(HttpHeaders.LOCATION,
                        "http://localhost:5173/#/purchases/"+id));
        vn.server().verify();
        assertThat(read(bearer(get("/api/v1/orders/"+id))).path("status").asText()).isEqualTo("PAID");

        jdbc.sql("UPDATE vnpay_checkouts SET checked_at=NULL WHERE order_id=:id").param("id",UUID.fromString(id)).update();
        vn.server().reset();
        vn.server().expect(requestTo(QUERY))
                .andRespond(withSuccess(json.writeValueAsString(queryResult(reference,"7900000","1123499","02")),MediaType.APPLICATION_JSON));
        var verified=read(bearer(post("/api/v1/payments/verify").contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(Map.of("orderId",id)))));
        assertThat(verified.path("status").asText()).isEqualTo("REFUNDED");
        assertThat(read(bearer(get("/api/v1/decks/65000000-0000-4000-8000-000000000102/cards"))).size()).isEqualTo(1);
        vn.server().verify();
    }

    @Test
    void signedReturnCancelsOrderConfirmsWithoutPollThrottleAndExpiresStaleCheckout() throws Exception {
        String product="65200000-0000-4000-8000-000000000103";
        var canceledOrder=create(product);
        String canceledId=canceledOrder.path("id").asText();
        var cancelCallback=Map.of("vnp_TmnCode",MERCHANT,"vnp_TxnRef",ref(canceledId),"vnp_ResponseCode","24",
                "vnp_TransactionStatus","02","vnp_TransactionNo","0","vnp_Amount","5900000");
        http.perform(callbackRequest(RETURN,cancelCallback,sign(VnPayProtocol.canonical(cancelCallback))))
                .andExpect(status().isSeeOther())
                .andExpect(header().string(HttpHeaders.LOCATION,"http://localhost:5173/#/purchases/"+canceledId));
        assertThat(read(bearer(get("/api/v1/orders/"+canceledId))).path("status").asText()).isEqualTo("CANCELED");

        // Learner can immediately create a fresh order after canceling on VNPay.
        var staleOrder=create(product);
        String staleId=staleOrder.path("id").asText();
        assertThat(staleId).isNotEqualTo(canceledId);
        jdbc.sql("UPDATE orders SET created_at=now() - interval '20 minutes' WHERE id=:id")
                .param("id",UUID.fromString(staleId)).update();
        vn.server().expect(requestTo(QUERY))
                .andRespond(withSuccess(json.writeValueAsString(Map.of("vnp_ResponseCode","91")),MediaType.APPLICATION_JSON));
        var expired=read(bearer(post("/api/v1/payments/verify").contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(Map.of("orderId",staleId)))));
        assertThat(expired.path("status").asText()).isEqualTo("EXPIRED");
        vn.server().verify();

        // Creating a new order automatically expires a stale PENDING checkout (>16m) and issues a fresh URL.
        var abandonedOrder=create(product);
        String abandonedId=abandonedOrder.path("id").asText();
        jdbc.sql("UPDATE orders SET created_at=now() - interval '20 minutes' WHERE id=:id")
                .param("id",UUID.fromString(abandonedId)).update();
        var freshOrder=create(product);
        assertThat(freshOrder.path("id").asText()).isNotEqualTo(abandonedId);
        assertThat(read(bearer(get("/api/v1/orders/"+abandonedId))).path("status").asText()).isEqualTo("EXPIRED");
        jdbc.sql("UPDATE orders SET status='EXPIRED' WHERE id=:id")
                .param("id",UUID.fromString(freshOrder.path("id").asText())).update();

        // Signed return callback confirms PAID even if a background poll just updated checked_at.
        vn.server().reset();
        var paidOrder=create(product);
        String paidId=paidOrder.path("id").asText();
        jdbc.sql("UPDATE vnpay_checkouts SET checked_at=now() WHERE order_id=:id")
                .param("id",UUID.fromString(paidId)).update();
        String txn="1123409";
        var paidCallback=callback(paidId,"5900000",txn);
        vn.server().expect(requestTo(QUERY))
                .andRespond(withSuccess(json.writeValueAsString(queryResult(ref(paidId),"5900000",txn,"01")),MediaType.APPLICATION_JSON));
        http.perform(callbackRequest(RETURN,paidCallback,sign(VnPayProtocol.canonical(paidCallback))))
                .andExpect(status().isSeeOther())
                .andExpect(header().string(HttpHeaders.LOCATION,"http://localhost:5173/#/purchases/"+paidId));
        assertThat(read(bearer(get("/api/v1/orders/"+paidId))).path("status").asText()).isEqualTo("PAID");
        vn.server().verify();

        // When QueryDr returns gateway error 99, a verified HMAC-SHA512 return callback still confirms the Sandbox order.
        jdbc.sql("UPDATE orders SET status='CANCELED' WHERE id=:id").param("id",UUID.fromString(paidId)).update();
        jdbc.sql("DELETE FROM entitlements WHERE user_id=(SELECT user_id FROM orders WHERE id=:id)")
                .param("id",UUID.fromString(paidId)).update();
        vn.server().reset();
        var fallbackOrder=create(product);
        String fallbackId=fallbackOrder.path("id").asText();
        var fallbackCallback=callback(fallbackId,"5900000","1123410");
        vn.server().expect(requestTo(QUERY))
                .andRespond(withSuccess(json.writeValueAsString(Map.of("vnp_ResponseCode","99","vnp_Message","Unexpected error")),MediaType.APPLICATION_JSON));
        http.perform(callbackRequest(RETURN,fallbackCallback,sign(VnPayProtocol.canonical(fallbackCallback))))
                .andExpect(status().isSeeOther())
                .andExpect(header().string(HttpHeaders.LOCATION,"http://localhost:5173/#/purchases/"+fallbackId));
        assertThat(read(bearer(get("/api/v1/orders/"+fallbackId))).path("status").asText()).isEqualTo("PAID");
        vn.server().verify();

        // Mobile orders receive an HTML handoff page that opens the native deep link on iOS/Android.
        jdbc.sql("UPDATE orders SET status='CANCELED' WHERE id=:id").param("id",UUID.fromString(fallbackId)).update();
        jdbc.sql("DELETE FROM entitlements WHERE user_id=(SELECT user_id FROM orders WHERE id=:id)")
                .param("id",UUID.fromString(fallbackId)).update();
        vn.server().reset();
        var mobileOrder=read(bearer(post("/api/v1/orders").contentType(MediaType.APPLICATION_JSON).content(
                json.writeValueAsString(Map.of("requestId",UUID.randomUUID(),"productId",product,"returnChannel","MOBILE")))));
        String mobileId=mobileOrder.path("id").asText();
        String mobileTxn="1123411";
        var mobileCallback=callback(mobileId,"5900000",mobileTxn);
        vn.server().expect(requestTo(QUERY))
                .andRespond(withSuccess(json.writeValueAsString(queryResult(ref(mobileId),"5900000",mobileTxn,"01")),MediaType.APPLICATION_JSON));
        String html=http.perform(callbackRequest(RETURN,mobileCallback,sign(VnPayProtocol.canonical(mobileCallback))))
                .andExpect(status().isOk())
                .andExpect(content().contentTypeCompatibleWith(MediaType.TEXT_HTML))
                .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);
        assertThat(html).contains("hochan://app/purchases/"+mobileId)
                .contains("intent://app/purchases/"+mobileId+"#Intent;scheme=hochan;package=com.koreanlearning.learner;end")
                .contains("Thanh toán thành công");
        assertThat(read(bearer(get("/api/v1/orders/"+mobileId))).path("status").asText()).isEqualTo("PAID");
        vn.server().verify();
    }

    private JsonNode create(String product) throws Exception {
        return read(bearer(post("/api/v1/orders").contentType(MediaType.APPLICATION_JSON).content(
                json.writeValueAsString(Map.of("requestId",UUID.randomUUID(),"productId",product)))));
    }

    private JsonNode read(MockHttpServletRequestBuilder request) throws Exception {
        return json.readTree(http.perform(request).andExpect(status().isOk()).andReturn().getResponse().getContentAsByteArray());
    }

    private static MockHttpServletRequestBuilder bearer(MockHttpServletRequestBuilder builder) {
        return builder.header(HttpHeaders.AUTHORIZATION,"Bearer "+BUYER);
    }

    private static MockHttpServletRequestBuilder callbackRequest(String path, Map<String,String> payload, String sig) {
        var request=get(path).param("vnp_SecureHash",sig);
        payload.forEach((name,value)->request.param(name,value));
        return request;
    }

    private static Map<String,String> callback(String order, String amount, String reference) {
        return Map.of("vnp_TmnCode",MERCHANT,"vnp_TxnRef",ref(order),"vnp_ResponseCode","00",
                "vnp_TransactionStatus","00","vnp_TransactionNo",reference,"vnp_PayDate","20261225110000","vnp_Amount",amount);
    }

    private static String ref(String order) { return order.replace("-",""); }

    private static Map<String,String> queryResult(String ref,String amount,String transaction,String type) throws Exception {
        var row=new LinkedHashMap<String,String>();
        var values=List.of("reply1","querydr","00","OK",MERCHANT,ref,amount,"NCB","20261225110000",transaction,type,"00","Thanh toan","","");
        var names=List.of("vnp_ResponseId","vnp_Command","vnp_ResponseCode","vnp_Message","vnp_TmnCode","vnp_TxnRef",
                "vnp_Amount","vnp_BankCode","vnp_PayDate","vnp_TransactionNo","vnp_TransactionType","vnp_TransactionStatus",
                "vnp_OrderInfo","vnp_PromotionCode","vnp_PromotionAmount");
        for (int i=0;i<names.size();i++) row.put(names.get(i),values.get(i));
        row.put("vnp_SecureHash",sign(String.join("|",values)));
        return row;
    }

    private static Map<String,String> fields(URI uri) {
        var result=new LinkedHashMap<String,String>();
        for (String item : uri.getRawQuery().split("&")) {
            var pair=item.split("=",2);
            result.put(URLDecoder.decode(pair[0],StandardCharsets.UTF_8),URLDecoder.decode(pair[1],StandardCharsets.UTF_8));
        }
        return result;
    }

    private static String sign(String text) throws Exception {
        var hmac=javax.crypto.Mac.getInstance("HmacSHA512");
        hmac.init(new javax.crypto.spec.SecretKeySpec(KEY.getBytes(StandardCharsets.UTF_8),"HmacSHA512"));
        return java.util.HexFormat.of().formatHex(hmac.doFinal(text.getBytes(StandardCharsets.UTF_8)));
    }
}
