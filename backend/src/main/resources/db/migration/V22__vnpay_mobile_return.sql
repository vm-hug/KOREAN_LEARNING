ALTER TABLE vnpay_checkouts
    ADD COLUMN return_channel varchar(10) NOT NULL DEFAULT 'WEB'
        CHECK (return_channel IN ('WEB', 'MOBILE'));
