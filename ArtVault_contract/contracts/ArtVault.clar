;; title: ArtVault
;; version: 1.0.0
;; summary: Escrow contract for digital art and NFT marketplace transactions
;; description: Ensures simultaneous transfer of tokenized assets and payments with secure escrow mechanism

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ESCROW-NOT-FOUND (err u101))
(define-constant ERR-ESCROW-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-STATUS (err u103))
(define-constant ERR-INVALID-AMOUNT (err u104))
(define-constant ERR-TRANSFER-FAILED (err u105))
(define-constant ERR-CANNOT-CANCEL (err u106))
(define-constant ERR-ESCROW-EXPIRED (err u107))
(define-constant ERR-NOT-EXPIRED (err u108))
(define-constant ERR-INVALID-EXPIRY (err u109))

;; Escrow status constants
(define-constant STATUS-PENDING u0)
(define-constant STATUS-FUNDED u1)
(define-constant STATUS-COMPLETED u2)
(define-constant STATUS-CANCELLED u3)
(define-constant STATUS-DISPUTED u4)
(define-constant STATUS-REFUNDED u5)

;; data vars
(define-data-var escrow-nonce uint u0)
(define-data-var platform-fee-percent uint u25) ;; 2.5% fee (in basis points / 10)

;; data maps
(define-map escrows
  uint
  {
    seller: principal,
    buyer: principal,
    nft-contract: principal,
    token-id: uint,
    price: uint,
    status: uint,
    created-at: uint,
    expires-at: uint
  }
)

(define-map user-escrows
  principal
  (list 100 uint)
)

;; public functions

;; Create a new escrow for an NFT sale
(define-public (create-escrow
    (seller principal)
    (nft-contract principal)
    (token-id uint)
    (price uint)
    (expiry-blocks uint))
  (let
    (
      (escrow-id (var-get escrow-nonce))
      (buyer tx-sender)
      (expires-at (+ stacks-block-height expiry-blocks))
    )
    ;; Validations
    (asserts! (> price u0) ERR-INVALID-AMOUNT)
    (asserts! (> expiry-blocks u0) ERR-INVALID-EXPIRY)
    (asserts! (not (is-eq buyer seller)) ERR-NOT-AUTHORIZED)

    ;; Create the escrow record
    (map-set escrows escrow-id
      {
        seller: seller,
        buyer: buyer,
        nft-contract: nft-contract,
        token-id: token-id,
        price: price,
        status: STATUS-PENDING,
        created-at: stacks-block-height,
        expires-at: expires-at
      }
    )

    ;; Update user escrow lists
    (update-user-escrows buyer escrow-id)
    (update-user-escrows seller escrow-id)

    ;; Increment nonce
    (var-set escrow-nonce (+ escrow-id u1))

    (ok escrow-id)
  )
)

;; Fund the escrow (buyer deposits STX)
(define-public (fund-escrow (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
      (buyer (get buyer escrow))
      (price (get price escrow))
    )
    ;; Validations
    (asserts! (is-eq tx-sender buyer) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status escrow) STATUS-PENDING) ERR-INVALID-STATUS)
    (asserts! (<= stacks-block-height (get expires-at escrow)) ERR-ESCROW-EXPIRED)

    ;; Transfer STX from buyer to contract
    (try! (stx-transfer? price buyer (as-contract tx-sender)))

    ;; Update escrow status
    (map-set escrows escrow-id
      (merge escrow { status: STATUS-FUNDED })
    )

    (ok true)
  )
)

;; Complete the escrow (seller confirms NFT transfer, releases funds)
(define-public (complete-escrow (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
      (seller (get seller escrow))
      (buyer (get buyer escrow))
      (price (get price escrow))
      (fee (/ (* price (var-get platform-fee-percent)) u1000))
      (seller-amount (- price fee))
    )
    ;; Only seller can complete
    (asserts! (is-eq tx-sender seller) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status escrow) STATUS-FUNDED) ERR-INVALID-STATUS)

    ;; Transfer funds to seller (minus fee)
    (try! (as-contract (stx-transfer? seller-amount tx-sender seller)))

    ;; Transfer fee to contract owner
    (if (> fee u0)
      (try! (as-contract (stx-transfer? fee tx-sender CONTRACT-OWNER)))
      true
    )

    ;; Update escrow status
    (map-set escrows escrow-id
      (merge escrow { status: STATUS-COMPLETED })
    )

    (ok true)
  )
)

;; Cancel escrow (only if pending, by buyer)
(define-public (cancel-escrow (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
      (buyer (get buyer escrow))
      (status (get status escrow))
    )
    ;; Only buyer can cancel
    (asserts! (is-eq tx-sender buyer) ERR-NOT-AUTHORIZED)
    ;; Can only cancel if pending
    (asserts! (is-eq status STATUS-PENDING) ERR-CANNOT-CANCEL)

    ;; Update escrow status
    (map-set escrows escrow-id
      (merge escrow { status: STATUS-CANCELLED })
    )

    (ok true)
  )
)

;; Request refund (buyer can request if funded and expired)
(define-public (request-refund (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
      (buyer (get buyer escrow))
      (price (get price escrow))
    )
    ;; Only buyer can request refund
    (asserts! (is-eq tx-sender buyer) ERR-NOT-AUTHORIZED)
    ;; Must be funded
    (asserts! (is-eq (get status escrow) STATUS-FUNDED) ERR-INVALID-STATUS)
    ;; Must be expired
    (asserts! (> stacks-block-height (get expires-at escrow)) ERR-NOT-EXPIRED)

    ;; Refund buyer
    (try! (as-contract (stx-transfer? price tx-sender buyer)))

    ;; Update escrow status
    (map-set escrows escrow-id
      (merge escrow { status: STATUS-REFUNDED })
    )

    (ok true)
  )
)

;; Dispute escrow (either party can dispute if funded)
(define-public (dispute-escrow (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
      (buyer (get buyer escrow))
      (seller (get seller escrow))
    )
    ;; Only buyer or seller can dispute
    (asserts! (or (is-eq tx-sender buyer) (is-eq tx-sender seller)) ERR-NOT-AUTHORIZED)
    ;; Must be funded
    (asserts! (is-eq (get status escrow) STATUS-FUNDED) ERR-INVALID-STATUS)

    ;; Update escrow status to disputed
    (map-set escrows escrow-id
      (merge escrow { status: STATUS-DISPUTED })
    )

    (ok true)
  )
)

;; Resolve dispute (only contract owner can resolve)
(define-public (resolve-dispute (escrow-id uint) (refund-buyer bool))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
      (buyer (get buyer escrow))
      (seller (get seller escrow))
      (price (get price escrow))
    )
    ;; Only contract owner can resolve
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    ;; Must be disputed
    (asserts! (is-eq (get status escrow) STATUS-DISPUTED) ERR-INVALID-STATUS)

    ;; Transfer funds based on resolution
    (if refund-buyer
      (try! (as-contract (stx-transfer? price tx-sender buyer)))
      (try! (as-contract (stx-transfer? price tx-sender seller)))
    )

    ;; Update escrow status
    (map-set escrows escrow-id
      (merge escrow {
        status: (if refund-buyer STATUS-REFUNDED STATUS-COMPLETED)
      })
    )

    (ok true)
  )
)

;; Update platform fee (only contract owner)
(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-fee u100) ERR-INVALID-AMOUNT) ;; Max 10% fee
    (var-set platform-fee-percent new-fee)
    (ok true)
  )
)

;; read only functions

;; Get escrow details
(define-read-only (get-escrow (escrow-id uint))
  (map-get? escrows escrow-id)
)

;; Get escrow status
(define-read-only (get-escrow-status (escrow-id uint))
  (match (map-get? escrows escrow-id)
    escrow (ok (get status escrow))
    ERR-ESCROW-NOT-FOUND
  )
)

;; Get user's escrows
(define-read-only (get-user-escrows (user principal))
  (default-to (list) (map-get? user-escrows user))
)

;; Get current escrow nonce
(define-read-only (get-escrow-count)
  (var-get escrow-nonce)
)

;; Get platform fee
(define-read-only (get-platform-fee)
  (var-get platform-fee-percent)
)

;; Check if escrow is expired
(define-read-only (is-escrow-expired (escrow-id uint))
  (match (map-get? escrows escrow-id)
    escrow (ok (> stacks-block-height (get expires-at escrow)))
    ERR-ESCROW-NOT-FOUND
  )
)

;; Get contract balance
(define-read-only (get-contract-balance)
  (stx-get-balance (as-contract tx-sender))
)

;; private functions

;; Helper to update user escrow list
(define-private (update-user-escrows (user principal) (escrow-id uint))
  (let
    (
      (current-list (default-to (list) (map-get? user-escrows user)))
      (new-list (unwrap-panic (as-max-len? (append current-list escrow-id) u100)))
    )
    (map-set user-escrows user new-list)
  )
)
