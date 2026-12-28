package com.koreanlearning.commerce;

import static com.koreanlearning.commerce.CommerceDtos.*;

import com.koreanlearning.common.Page;
import com.koreanlearning.security.FirebaseIdentity;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import java.io.IOException;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.MediaType;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.CacheControl;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1")
class CommerceController {
    private final CommerceService service;

    CommerceController(CommerceService service) { this.service=service; }

    @GetMapping("/products")
    Page<Product> products(@AuthenticationPrincipal FirebaseIdentity who, @RequestParam(required=false) UUID deckId,
                           @RequestParam(defaultValue="0") int page, @RequestParam(defaultValue="20") int size) {
        return service.products(who,deckId,false,page,size);
    }

    @PostMapping("/orders")
    Order create(@AuthenticationPrincipal FirebaseIdentity who,@Valid @RequestBody NewOrder input,HttpServletRequest request) {
        return service.order(who,input,request.getRemoteAddr());
    }

    @GetMapping("/orders/{id}")
    Order detail(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id) { return service.details(who,id); }

    @GetMapping("/orders")
    Page<Order> purchases(@AuthenticationPrincipal FirebaseIdentity who,@RequestParam(defaultValue="0") int page,
                          @RequestParam(defaultValue="20") int size) { return service.orders(who,false,null,page,size); }

    @PostMapping("/payments/verify")
    Order verify(@AuthenticationPrincipal FirebaseIdentity who,@Valid @RequestBody Verify input) { return service.verify(who,input.orderId()); }

    @PostMapping("/payments/restore")
    RestoreResult restore(@AuthenticationPrincipal FirebaseIdentity who) { return service.restore(who); }

    @PostMapping("/payments/mock/orders/{id}")
    Order checkout(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id,@Valid @RequestBody DemoPayment input) {
        return service.checkout(who,id,input);
    }

    @GetMapping("/me/entitlements")
    Page<Entitlement> entitlements(@AuthenticationPrincipal FirebaseIdentity who,@RequestParam(defaultValue="0") int page,
                                   @RequestParam(defaultValue="20") int size) { return service.entitlements(who,page,size); }

    @PostMapping(path="/webhooks/payments/{provider}",consumes=MediaType.APPLICATION_JSON_VALUE)
    Map<String,Boolean> webhook(@PathVariable String provider,
                                @RequestHeader(value="X-Payment-Signature",required=false) String sign,
                                @RequestHeader(value="X-Payment-Timestamp",required=false) String timestamp,
                                HttpServletRequest request) throws IOException {
        service.webhook(provider,request.getInputStream().readNBytes(4097),timestamp,sign);
        return Map.of("received",true);
    }

    @GetMapping("/webhooks/payments/vnpay")
    CommerceService.VnPayAck vnpayIpn(HttpServletRequest request) { return service.vnpayIpn(request.getParameterMap()); }

    @GetMapping("/payments/vnpay/return")
    ResponseEntity<?> vnpayReturn(HttpServletRequest request) {
        var result=service.vnpayReturn(request.getParameterMap());
        if (result.html()!=null) {
            return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                    .header("Referrer-Policy","no-referrer")
                    .header("Content-Security-Policy","default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'")
                    .contentType(MediaType.parseMediaType("text/html;charset=UTF-8"))
                    .body(result.html());
        }
        return ResponseEntity.status(HttpStatus.SEE_OTHER).cacheControl(CacheControl.noStore())
                .header("Referrer-Policy","no-referrer").location(result.location()).build();
    }

    @PostMapping("/admin/commerce/vnpay/orders/{id}/verify")
    Order vnpayReconcile(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id) {
        return service.verifyVnPayAdmin(who,id);
    }

    @GetMapping("/admin/products")
    Page<Product> adminProducts(@AuthenticationPrincipal FirebaseIdentity who,@RequestParam(defaultValue="0") int page,
                                @RequestParam(defaultValue="20") int size) {
        return service.products(who,null,true,page,size);
    }

    @PostMapping("/admin/products")
    Product createProduct(@AuthenticationPrincipal FirebaseIdentity who,@Valid @RequestBody ProductWrite input) {
        return service.saveProduct(who,null,input);
    }

    @PutMapping("/admin/products/{id}")
    Product updateProduct(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id,
                          @Valid @RequestBody ProductWrite input) { return service.saveProduct(who,id,input); }

    @GetMapping("/admin/orders")
    Page<Order> adminOrders(@AuthenticationPrincipal FirebaseIdentity who,@RequestParam(required=false) Status status,
                            @RequestParam(defaultValue="0") int page,@RequestParam(defaultValue="20") int size) {
        return service.orders(who,true,status,page,size);
    }

    @GetMapping("/admin/commerce/revenue")
    List<Revenue> revenue(@AuthenticationPrincipal FirebaseIdentity who) { return service.revenue(who); }

    @PostMapping("/admin/commerce/mock/orders/{id}/refund")
    Order refund(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id) { return service.refund(who,id); }
}
