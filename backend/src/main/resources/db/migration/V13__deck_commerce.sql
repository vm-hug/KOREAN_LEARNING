CREATE TABLE products (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    type varchar(8) NOT NULL DEFAULT 'DECK' CHECK (type IN ('DECK','PLAN')),
    deck_id uuid UNIQUE REFERENCES decks(id),
    name varchar(120) NOT NULL,
    price_minor bigint NOT NULL CHECK (price_minor BETWEEN 1 AND 999999999),
    currency char(3) NOT NULL CHECK (currency ~ '^[A-Z]{3}$'),
    active boolean NOT NULL DEFAULT true,
    version integer NOT NULL DEFAULT 1,
    updated_at timestamptz NOT NULL DEFAULT now(),
    CHECK ((type='DECK') = (deck_id IS NOT NULL))
);

CREATE TABLE product_provider_ids (
    product_id uuid REFERENCES products(id),
    provider varchar(20),
    provider_product_id varchar(120) NOT NULL,
    PRIMARY KEY (product_id,provider),
    UNIQUE (provider,provider_product_id)
);

CREATE TABLE orders (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES users(id),
    product_id uuid NOT NULL REFERENCES products(id),
    product_name varchar(120) NOT NULL,
    provider varchar(20) NOT NULL,
    amount_minor bigint NOT NULL CHECK (amount_minor > 0),
    currency char(3) NOT NULL,
    status varchar(10) NOT NULL CHECK (status IN ('PENDING','PAID','FAILED','CANCELED','EXPIRED','REFUNDED')),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (id,user_id,product_id)
);
CREATE UNIQUE INDEX orders_single_pending_idx ON orders(user_id,product_id,provider) WHERE status='PENDING';
CREATE INDEX orders_user_history_idx ON orders(user_id,created_at DESC,id);

CREATE TABLE order_requests (
    user_id uuid REFERENCES users(id),
    request_id uuid,
    product_id uuid NOT NULL REFERENCES products(id),
    order_id uuid NOT NULL,
    PRIMARY KEY (user_id,request_id),
    FOREIGN KEY (order_id,user_id,product_id) REFERENCES orders(id,user_id,product_id)
);

CREATE TABLE payments (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id uuid NOT NULL UNIQUE REFERENCES orders(id),
    provider varchar(20) NOT NULL,
    provider_transaction_id varchar(120) NOT NULL,
    amount_minor bigint NOT NULL CHECK (amount_minor > 0),
    currency char(3) NOT NULL,
    status varchar(10) NOT NULL CHECK (status IN ('PAID','REFUNDED')),
    verified_at timestamptz NOT NULL DEFAULT now(),
    refunded_at timestamptz,
    UNIQUE (provider,provider_transaction_id),
    CHECK ((status='REFUNDED') = (refunded_at IS NOT NULL))
);

CREATE TABLE payment_events (
    provider varchar(20),
    provider_event_id varchar(120),
    order_id uuid NOT NULL REFERENCES orders(id),
    received_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (provider,provider_event_id)
);

CREATE TABLE entitlements (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES users(id),
    product_id uuid NOT NULL REFERENCES products(id),
    payment_id uuid NOT NULL UNIQUE REFERENCES payments(id),
    status varchar(8) NOT NULL CHECK (status IN ('ACTIVE','REVOKED','EXPIRED')),
    starts_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz,
    revoked_at timestamptz,
    CHECK ((status='REVOKED') = (revoked_at IS NOT NULL))
);
CREATE UNIQUE INDEX entitlement_active_idx ON entitlements(user_id,product_id) WHERE status='ACTIVE';

CREATE TABLE mock_checkouts (
    order_id uuid PRIMARY KEY REFERENCES orders(id),
    status varchar(10) NOT NULL CHECK (status IN ('PENDING','PAID','FAILED','CANCELED','EXPIRED','REFUNDED')),
    transaction_id uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES users(id),
    product_id uuid NOT NULL REFERENCES products(id),
    amount_minor bigint NOT NULL CHECK (amount_minor > 0),
    currency char(3) NOT NULL,
    CHECK (currency ~ '^[A-Z]{3}$'),
    expires_at timestamptz NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE VIEW study_paid_decks AS
SELECT e.user_id,p.deck_id
FROM entitlements e JOIN products p ON p.id=e.product_id JOIN decks d ON d.id=p.deck_id
WHERE e.status='ACTIVE' AND e.starts_at<=now() AND (e.expires_at IS NULL OR e.expires_at>now())
  AND d.publication_status='PUBLISHED' AND d.access_type='PAID';

CREATE OR REPLACE VIEW study_library_decks AS
SELECT owner_id AS user_id, id AS deck_id
FROM decks WHERE owner_id IS NOT NULL AND publication_status='PUBLISHED'
UNION ALL
SELECT ud.user_id,ud.deck_id
FROM user_decks ud JOIN decks d ON d.id=ud.deck_id
WHERE d.owner_id IS NULL AND d.publication_status='PUBLISHED' AND d.access_type='FREE'
UNION ALL
SELECT user_id,deck_id FROM study_paid_decks;

CREATE VIEW deck_sale_offers AS
SELECT p.id AS product_id,p.deck_id,p.price_minor,p.currency
FROM products p JOIN decks d ON d.id=p.deck_id
WHERE p.active AND d.owner_id IS NULL AND d.publication_status='PUBLISHED' AND d.access_type='PAID';

CREATE TABLE vnpay_checkouts (
    order_id uuid PRIMARY KEY REFERENCES orders(id),
    merchant_code varchar(8) NOT NULL,
    transaction_ref varchar(32) NOT NULL UNIQUE,
    transaction_date varchar(14) NOT NULL,
    checkout_url text NOT NULL,
    checked_at timestamptz
);
