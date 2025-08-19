;; Housing and Transportation Contract
;; Manages housing arrangements and transportation coordination for seasonal workers

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-UNIT-NOT-FOUND (err u101))
(define-constant ERR-INVALID-INPUT (err u102))
(define-constant ERR-ALREADY-EXISTS (err u103))
(define-constant ERR-CAPACITY-EXCEEDED (err u104))
(define-constant ERR-WORKER-NOT-FOUND (err u105))
(define-constant ERR-ASSIGNMENT-NOT-FOUND (err u106))

;; Data Variables
(define-data-var next-unit-id uint u1)
(define-data-var next-transport-id uint u1)
(define-data-var total-housing-units uint u0)
(define-data-var total-transport-routes uint u0)

;; Data Maps
(define-map housing-units
  { unit-id: uint }
  {
    address: (string-ascii 200),
    capacity: uint,
    current-occupancy: uint,
    unit-type: (string-ascii 50),
    safety-rating: uint,
    compliance-status: (string-ascii 20),
    amenities: (string-ascii 300),
    monthly-cost: uint,
    manager: principal,
    is-active: bool,
    last-inspection: uint
  }
)

(define-map housing-assignments
  { worker-id: uint }
  {
    unit-id: uint,
    assignment-date: uint,
    end-date: (optional uint),
    bed-number: uint,
    is-active: bool,
    monthly-rent: uint
  }
)

(define-map unit-occupants
  { unit-id: uint, bed-number: uint }
  {
    worker-id: uint,
    assignment-date: uint,
    is-occupied: bool
  }
)

(define-map transportation-routes
  { route-id: uint }
  {
    route-name: (string-ascii 100),
    pickup-location: (string-ascii 200),
    destination: (string-ascii 200),
    departure-time: (string-ascii 20),
    capacity: uint,
    current-riders: uint,
    cost-per-ride: uint,
    driver: principal,
    vehicle-info: (string-ascii 100),
    is-active: bool
  }
)

(define-map transport-assignments
  { worker-id: uint, route-id: uint }
  {
    assignment-date: uint,
    is-regular: bool,
    days-of-week: (string-ascii 20),
    is-active: bool
  }
)

(define-map authorized-managers
  { manager: principal }
  { is-authorized: bool }
)

(define-map housing-inspections
  { unit-id: uint, inspection-id: uint }
  {
    inspector: principal,
    inspection-date: uint,
    safety-score: uint,
    compliance-score: uint,
    notes: (string-ascii 500),
    passed: bool
  }
)

(define-map unit-inspection-count
  { unit-id: uint }
  { count: uint }
)

;; Authorization Functions
(define-public (authorize-manager (manager principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set authorized-managers { manager: manager } { is-authorized: true }))
  )
)

(define-public (revoke-manager (manager principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set authorized-managers { manager: manager } { is-authorized: false }))
  )
)

;; Housing Unit Management Functions
(define-public (register-housing-unit
  (address (string-ascii 200))
  (capacity uint)
  (unit-type (string-ascii 50))
  (amenities (string-ascii 300))
  (monthly-cost uint)
)
  (let
    (
      (unit-id (var-get next-unit-id))
      (manager-auth (default-to { is-authorized: false } (map-get? authorized-managers { manager: tx-sender })))
    )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (get is-authorized manager-auth)) ERR-NOT-AUTHORIZED)
    (asserts! (> (len address) u0) ERR-INVALID-INPUT)
    (asserts! (> capacity u0) ERR-INVALID-INPUT)
    (asserts! (> monthly-cost u0) ERR-INVALID-INPUT)

    (map-set housing-units
      { unit-id: unit-id }
      {
        address: address,
        capacity: capacity,
        current-occupancy: u0,
        unit-type: unit-type,
        safety-rating: u0,
        compliance-status: "pending",
        amenities: amenities,
        monthly-cost: monthly-cost,
        manager: tx-sender,
        is-active: true,
        last-inspection: u0
      }
    )

    (map-set unit-inspection-count
      { unit-id: unit-id }
      { count: u0 }
    )

    (var-set next-unit-id (+ unit-id u1))
    (var-set total-housing-units (+ (var-get total-housing-units) u1))

    (ok unit-id)
  )
)

(define-public (update-housing-unit
  (unit-id uint)
  (address (string-ascii 200))
  (capacity uint)
  (amenities (string-ascii 300))
  (monthly-cost uint)
)
  (let
    (
      (unit-data (unwrap! (map-get? housing-units { unit-id: unit-id }) ERR-UNIT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get manager unit-data)) ERR-NOT-AUTHORIZED)
    (asserts! (>= capacity (get current-occupancy unit-data)) ERR-CAPACITY-EXCEEDED)

    (ok (map-set housing-units
      { unit-id: unit-id }
      (merge unit-data {
        address: address,
        capacity: capacity,
        amenities: amenities,
        monthly-cost: monthly-cost
      })
    ))
  )
)

;; Housing Assignment Functions
(define-public (assign-housing
  (worker-id uint)
  (unit-id uint)
  (bed-number uint)
  (monthly-rent uint)
)
  (let
    (
      (unit-data (unwrap! (map-get? housing-units { unit-id: unit-id }) ERR-UNIT-NOT-FOUND))
      (existing-assignment (map-get? housing-assignments { worker-id: worker-id }))
      (bed-occupant (map-get? unit-occupants { unit-id: unit-id, bed-number: bed-number }))
    )
    (asserts! (is-eq tx-sender (get manager unit-data)) ERR-NOT-AUTHORIZED)
    (asserts! (< (get current-occupancy unit-data) (get capacity unit-data)) ERR-CAPACITY-EXCEEDED)
    (asserts! (<= bed-number (get capacity unit-data)) ERR-INVALID-INPUT)
    (asserts! (is-none existing-assignment) ERR-ALREADY-EXISTS)
    (asserts! (is-none bed-occupant) ERR-ALREADY-EXISTS)

    (map-set housing-assignments
      { worker-id: worker-id }
      {
        unit-id: unit-id,
        assignment-date: block-height,
        end-date: none,
        bed-number: bed-number,
        is-active: true,
        monthly-rent: monthly-rent
      }
    )

    (map-set unit-occupants
      { unit-id: unit-id, bed-number: bed-number }
      {
        worker-id: worker-id,
        assignment-date: block-height,
        is-occupied: true
      }
    )

    (map-set housing-units
      { unit-id: unit-id }
      (merge unit-data {
        current-occupancy: (+ (get current-occupancy unit-data) u1)
      })
    )

    (ok true)
  )
)

(define-public (end-housing-assignment (worker-id uint))
  (let
    (
      (assignment-data (unwrap! (map-get? housing-assignments { worker-id: worker-id }) ERR-ASSIGNMENT-NOT-FOUND))
      (unit-id (get unit-id assignment-data))
      (bed-number (get bed-number assignment-data))
      (unit-data (unwrap! (map-get? housing-units { unit-id: unit-id }) ERR-UNIT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get manager unit-data)) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active assignment-data) ERR-INVALID-INPUT)

    (map-set housing-assignments
      { worker-id: worker-id }
      (merge assignment-data {
        end-date: (some block-height),
        is-active: false
      })
    )

    (map-delete unit-occupants { unit-id: unit-id, bed-number: bed-number })

    (map-set housing-units
      { unit-id: unit-id }
      (merge unit-data {
        current-occupancy: (- (get current-occupancy unit-data) u1)
      })
    )

    (ok true)
  )
)

;; Transportation Management Functions
(define-public (create-transport-route
  (route-name (string-ascii 100))
  (pickup-location (string-ascii 200))
  (destination (string-ascii 200))
  (departure-time (string-ascii 20))
  (capacity uint)
  (cost-per-ride uint)
  (vehicle-info (string-ascii 100))
)
  (let
    (
      (route-id (var-get next-transport-id))
      (manager-auth (default-to { is-authorized: false } (map-get? authorized-managers { manager: tx-sender })))
    )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (get is-authorized manager-auth)) ERR-NOT-AUTHORIZED)
    (asserts! (> (len route-name) u0) ERR-INVALID-INPUT)
    (asserts! (> capacity u0) ERR-INVALID-INPUT)

    (map-set transportation-routes
      { route-id: route-id }
      {
        route-name: route-name,
        pickup-location: pickup-location,
        destination: destination,
        departure-time: departure-time,
        capacity: capacity,
        current-riders: u0,
        cost-per-ride: cost-per-ride,
        driver: tx-sender,
        vehicle-info: vehicle-info,
        is-active: true
      }
    )

    (var-set next-transport-id (+ route-id u1))
    (var-set total-transport-routes (+ (var-get total-transport-routes) u1))

    (ok route-id)
  )
)

(define-public (assign-transport
  (worker-id uint)
  (route-id uint)
  (is-regular bool)
  (days-of-week (string-ascii 20))
)
  (let
    (
      (route-data (unwrap! (map-get? transportation-routes { route-id: route-id }) ERR-UNIT-NOT-FOUND))
      (existing-assignment (map-get? transport-assignments { worker-id: worker-id, route-id: route-id }))
    )
    (asserts! (is-eq tx-sender (get driver route-data)) ERR-NOT-AUTHORIZED)
    (asserts! (< (get current-riders route-data) (get capacity route-data)) ERR-CAPACITY-EXCEEDED)
    (asserts! (is-none existing-assignment) ERR-ALREADY-EXISTS)

    (map-set transport-assignments
      { worker-id: worker-id, route-id: route-id }
      {
        assignment-date: block-height,
        is-regular: is-regular,
        days-of-week: days-of-week,
        is-active: true
      }
    )

    (map-set transportation-routes
      { route-id: route-id }
      (merge route-data {
        current-riders: (+ (get current-riders route-data) u1)
      })
    )

    (ok true)
  )
)

;; Inspection Functions
(define-public (conduct-housing-inspection
  (unit-id uint)
  (safety-score uint)
  (compliance-score uint)
  (notes (string-ascii 500))
)
  (let
    (
      (unit-data (unwrap! (map-get? housing-units { unit-id: unit-id }) ERR-UNIT-NOT-FOUND))
      (inspection-count-data (default-to { count: u0 } (map-get? unit-inspection-count { unit-id: unit-id })))
      (inspection-id (get count inspection-count-data))
      (passed (and (>= safety-score u7) (>= compliance-score u7)))
      (manager-auth (default-to { is-authorized: false } (map-get? authorized-managers { manager: tx-sender })))
    )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (get is-authorized manager-auth)) ERR-NOT-AUTHORIZED)
    (asserts! (<= safety-score u10) ERR-INVALID-INPUT)
    (asserts! (<= compliance-score u10) ERR-INVALID-INPUT)

    (map-set housing-inspections
      { unit-id: unit-id, inspection-id: inspection-id }
      {
        inspector: tx-sender,
        inspection-date: block-height,
        safety-score: safety-score,
        compliance-score: compliance-score,
        notes: notes,
        passed: passed
      }
    )

    (map-set unit-inspection-count
      { unit-id: unit-id }
      { count: (+ inspection-id u1) }
    )

    (map-set housing-units
      { unit-id: unit-id }
      (merge unit-data {
        safety-rating: safety-score,
        compliance-status: (if passed "compliant" "non-compliant"),
        last-inspection: block-height
      })
    )

    (ok inspection-id)
  )
)

;; Read-only Functions
(define-read-only (get-housing-unit (unit-id uint))
  (map-get? housing-units { unit-id: unit-id })
)

(define-read-only (get-housing-assignment (worker-id uint))
  (map-get? housing-assignments { worker-id: worker-id })
)

(define-read-only (get-transport-route (route-id uint))
  (map-get? transportation-routes { route-id: route-id })
)

(define-read-only (get-transport-assignment (worker-id uint) (route-id uint))
  (map-get? transport-assignments { worker-id: worker-id, route-id: route-id })
)

(define-read-only (get-unit-occupant (unit-id uint) (bed-number uint))
  (map-get? unit-occupants { unit-id: unit-id, bed-number: bed-number })
)

(define-read-only (get-housing-inspection (unit-id uint) (inspection-id uint))
  (map-get? housing-inspections { unit-id: unit-id, inspection-id: inspection-id })
)

(define-read-only (get-total-housing-units)
  (var-get total-housing-units)
)

(define-read-only (get-total-transport-routes)
  (var-get total-transport-routes)
)

(define-read-only (is-manager-authorized (manager principal))
  (default-to { is-authorized: false } (map-get? authorized-managers { manager: manager }))
)

;; Utility Functions
(define-read-only (get-unit-availability (unit-id uint))
  (match (map-get? housing-units { unit-id: unit-id })
    unit-data (- (get capacity unit-data) (get current-occupancy unit-data))
    u0
  )
)

(define-read-only (get-route-availability (route-id uint))
  (match (map-get? transportation-routes { route-id: route-id })
    route-data (- (get capacity route-data) (get current-riders route-data))
    u0
  )
)
