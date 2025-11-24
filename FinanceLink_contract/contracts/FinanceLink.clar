;; title: FinanceLink
;; version: 1.0.0
;; summary: An escrow protocol for trade financing
;; description: Secures loan principal and interest in tokenized form until
;;              the underlying trade obligation is fulfilled

;; traits
;;

;; token definitions
;; SIP-010 compliant fungible token representing escrow positions
(define-fungible-token escrow-token)

;; constants
;;
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-escrow-locked (err u106))
(define-constant err-escrow-expired (err u107))
(define-constant err-escrow-not-funded (err u108))
(define-constant err-invalid-status (err u109))
(define-constant err-trade-not-fulfilled (err u110))

;; Escrow status constants
(define-constant status-created u1)
(define-constant status-funded u2)
(define-constant status-completed u3)
(define-constant status-cancelled u4)

;; data vars
;;
(define-data-var escrow-nonce uint u0)
(define-data-var platform-fee-percentage uint u100) ;; 1% = 100 basis points

;; data maps
;;
;; Main escrow data structure
(define-map escrows
    uint
    {
        borrower: principal,
        lender: principal,
        principal-amount: uint,
        interest-amount: uint,
        total-amount: uint,
        deadline: uint,
        status: uint,
        trade-fulfilled: bool,
        created-at: uint,
        funded-at: (optional uint),
        completed-at: (optional uint)
    }
)

;; Track escrow balances
(define-map escrow-balances
    uint
    uint
)

;; Track user's escrow positions
(define-map user-escrows
    principal
    (list 100 uint)
)

;; Arbiter approval for trade fulfillment
(define-map arbiters
    principal
    bool
)

;; Trade fulfillment confirmations
(define-map trade-confirmations
    uint
    {
        arbiter: (optional principal),
        confirmed-at: (optional uint),
        notes: (string-ascii 256)
    }
)

;; public functions
;;

;; Initialize a new escrow agreement
(define-public (create-escrow
    (lender principal)
    (principal-amount uint)
    (interest-amount uint)
    (deadline uint))
    (let
        (
            (escrow-id (+ (var-get escrow-nonce) u1))
            (total-amount (+ principal-amount interest-amount))
            (borrower tx-sender)
        )
        ;; Validations
        (asserts! (> principal-amount u0) err-invalid-amount)
        (asserts! (>= interest-amount u0) err-invalid-amount)
        (asserts! (> deadline stacks-block-height) err-escrow-expired)
        (asserts! (not (is-eq borrower lender)) err-unauthorized)

        ;; Create escrow record
        (map-set escrows escrow-id
            {
                borrower: borrower,
                lender: lender,
                principal-amount: principal-amount,
                interest-amount: interest-amount,
                total-amount: total-amount,
                deadline: deadline,
                status: status-created,
                trade-fulfilled: false,
                created-at: stacks-block-height,
                funded-at: none,
                completed-at: none
            }
        )

        ;; Initialize balance
        (map-set escrow-balances escrow-id u0)

        ;; Add to user's escrow list
        (map-set user-escrows borrower
            (unwrap! (as-max-len? (append (get-user-escrows borrower) escrow-id) u100) err-owner-only)
        )
        (map-set user-escrows lender
            (unwrap! (as-max-len? (append (get-user-escrows lender) escrow-id) u100) err-owner-only)
        )

        ;; Update nonce
        (var-set escrow-nonce escrow-id)

        (print {
            event: "escrow-created",
            escrow-id: escrow-id,
            borrower: borrower,
            lender: lender,
            principal-amount: principal-amount,
            interest-amount: interest-amount,
            deadline: deadline
        })

        (ok escrow-id)
    )
)

;; Borrower funds the escrow with principal + interest
(define-public (fund-escrow (escrow-id uint) (amount uint))
    (let
        (
            (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
            (current-balance (default-to u0 (map-get? escrow-balances escrow-id)))
        )
        ;; Validations
        (asserts! (is-eq tx-sender (get borrower escrow)) err-unauthorized)
        (asserts! (is-eq (get status escrow) status-created) err-invalid-status)
        (asserts! (is-eq amount (get total-amount escrow)) err-invalid-amount)
        (asserts! (<= stacks-block-height (get deadline escrow)) err-escrow-expired)

        ;; Transfer STX to contract
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))

        ;; Mint escrow tokens to borrower as proof of deposit
        (try! (ft-mint? escrow-token amount tx-sender))

        ;; Update escrow status
        (map-set escrows escrow-id
            (merge escrow {
                status: status-funded,
                funded-at: (some stacks-block-height)
            })
        )

        ;; Update balance
        (map-set escrow-balances escrow-id amount)

        (print {
            event: "escrow-funded",
            escrow-id: escrow-id,
            amount: amount,
            funded-by: tx-sender
        })

        (ok true)
    )
)

;; Confirm trade obligation has been fulfilled (by arbiter or lender)
(define-public (confirm-trade-fulfillment (escrow-id uint) (notes (string-ascii 256)))
    (let
        (
            (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
            (is-arbiter (default-to false (map-get? arbiters tx-sender)))
            (is-lender (is-eq tx-sender (get lender escrow)))
        )
        ;; Validations
        (asserts! (or is-arbiter is-lender) err-unauthorized)
        (asserts! (is-eq (get status escrow) status-funded) err-invalid-status)

        ;; Record confirmation
        (map-set trade-confirmations escrow-id
            {
                arbiter: (some tx-sender),
                confirmed-at: (some stacks-block-height),
                notes: notes
            }
        )

        ;; Update escrow
        (map-set escrows escrow-id
            (merge escrow {
                trade-fulfilled: true
            })
        )

        (print {
            event: "trade-confirmed",
            escrow-id: escrow-id,
            confirmed-by: tx-sender,
            notes: notes
        })

        (ok true)
    )
)

;; Release funds to lender after trade fulfillment
(define-public (release-funds (escrow-id uint))
    (let
        (
            (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
            (balance (unwrap! (map-get? escrow-balances escrow-id) err-escrow-not-funded))
            (platform-fee (/ (* balance (var-get platform-fee-percentage)) u10000))
            (lender-amount (- balance platform-fee))
            (borrower (get borrower escrow))
        )
        ;; Validations
        (asserts! (is-eq (get status escrow) status-funded) err-invalid-status)
        (asserts! (get trade-fulfilled escrow) err-trade-not-fulfilled)
        (asserts! (or
            (is-eq tx-sender (get lender escrow))
            (is-eq tx-sender (get borrower escrow))
        ) err-unauthorized)

        ;; Burn escrow tokens from borrower
        (try! (ft-burn? escrow-token balance borrower))

        ;; Transfer funds from contract to lender (minus platform fee)
        (try! (as-contract (stx-transfer? lender-amount tx-sender (get lender escrow))))

        ;; Transfer platform fee to contract owner
        (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))

        ;; Update escrow status
        (map-set escrows escrow-id
            (merge escrow {
                status: status-completed,
                completed-at: (some stacks-block-height)
            })
        )

        ;; Clear balance
        (map-set escrow-balances escrow-id u0)

        (print {
            event: "funds-released",
            escrow-id: escrow-id,
            lender-amount: lender-amount,
            platform-fee: platform-fee
        })

        (ok true)
    )
)

;; Cancel and refund if trade not fulfilled by deadline
(define-public (cancel-escrow (escrow-id uint))
    (let
        (
            (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
            (balance (unwrap! (map-get? escrow-balances escrow-id) err-escrow-not-funded))
            (borrower (get borrower escrow))
        )
        ;; Validations
        (asserts! (is-eq tx-sender borrower) err-unauthorized)
        (asserts! (is-eq (get status escrow) status-funded) err-invalid-status)
        (asserts! (not (get trade-fulfilled escrow)) err-invalid-status)
        (asserts! (> stacks-block-height (get deadline escrow)) err-escrow-locked)

        ;; Burn escrow tokens from borrower
        (try! (ft-burn? escrow-token balance borrower))

        ;; Refund borrower
        (try! (as-contract (stx-transfer? balance tx-sender borrower)))

        ;; Update escrow status
        (map-set escrows escrow-id
            (merge escrow {
                status: status-cancelled,
                completed-at: (some stacks-block-height)
            })
        )

        ;; Clear balance
        (map-set escrow-balances escrow-id u0)

        (print {
            event: "escrow-cancelled",
            escrow-id: escrow-id,
            refunded-amount: balance
        })

        (ok true)
    )
)

;; Add or remove arbiters (owner only)
(define-public (set-arbiter (arbiter principal) (approved bool))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set arbiters arbiter approved)
        (ok true)
    )
)

;; Update platform fee (owner only)
(define-public (set-platform-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= new-fee u1000) err-invalid-amount) ;; Max 10%
        (var-set platform-fee-percentage new-fee)
        (ok true)
    )
)

;; read only functions
;;

;; Get escrow details
(define-read-only (get-escrow (escrow-id uint))
    (map-get? escrows escrow-id)
)

;; Get escrow balance
(define-read-only (get-escrow-balance (escrow-id uint))
    (map-get? escrow-balances escrow-id)
)

;; Get user's escrow positions
(define-read-only (get-user-escrows (user principal))
    (default-to (list) (map-get? user-escrows user))
)

;; Get trade confirmation details
(define-read-only (get-trade-confirmation (escrow-id uint))
    (map-get? trade-confirmations escrow-id)
)

;; Check if address is an arbiter
(define-read-only (is-arbiter (address principal))
    (default-to false (map-get? arbiters address))
)

;; Get current platform fee
(define-read-only (get-platform-fee)
    (var-get platform-fee-percentage)
)

;; Get total escrow count
(define-read-only (get-escrow-count)
    (var-get escrow-nonce)
)

;; Get escrow token balance
(define-read-only (get-escrow-token-balance (owner principal))
    (ft-get-balance escrow-token owner)
)

;; Calculate total amount needed for escrow
(define-read-only (calculate-total-amount (principal-amount uint) (interest-amount uint))
    (ok (+ principal-amount interest-amount))
)

;; Check if escrow is active
(define-read-only (is-escrow-active (escrow-id uint))
    (match (map-get? escrows escrow-id)
        escrow (ok (and
            (is-eq (get status escrow) status-funded)
            (<= stacks-block-height (get deadline escrow))
        ))
        (err err-not-found)
    )
)

;; private functions
;;
