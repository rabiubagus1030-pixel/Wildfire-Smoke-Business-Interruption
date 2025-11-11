;; title: airquality-oracle
;; version: 1.0.0
;; summary: Air Quality Oracle for PM2.5 and AQI data management
;; description: Manages air quality data from multiple sources (EPA, WAQI, satellite AOD)
;;              with calibration and validation mechanisms

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-unauthorized (err u100))
(define-constant err-invalid-data (err u101))
(define-constant err-stale-data (err u102))
(define-constant err-location-not-found (err u103))
(define-constant err-invalid-source (err u104))

;; Maximum age for data to be considered fresh (in blocks, ~24 hours)
(define-constant max-data-age u144)

;; Data source identifiers
(define-constant source-epa u1)
(define-constant source-waqi u2)
(define-constant source-satellite u3)

;; data vars
(define-data-var oracle-admin principal contract-owner)
(define-data-var total-readings uint u0)
(define-data-var calibration-factor uint u100) ;; Stored as percentage (100 = 1.0x)

;; data maps
;; Store PM2.5 readings by location
(define-map pm25-readings
  { location-id: uint }
  {
    pm25-value: uint,
    aqi-value: uint,
    source: uint,
    timestamp: uint,
    block-height: uint,
    latitude: int,
    longitude: int,
    validated: bool
  }
)

;; Store satellite AOD data
(define-map aod-data
  { location-id: uint }
  {
    aod-value: uint,
    timestamp: uint,
    block-height: uint,
    quality-flag: uint
  }
)

;; Track authorized data providers
(define-map authorized-providers
  { provider: principal }
  { authorized: bool, source-type: uint }
)

;; Historical readings for validation
(define-map reading-history
  { location-id: uint, reading-index: uint }
  { pm25: uint, aqi: uint, timestamp: uint }
)

;; Location metadata
(define-map location-info
  { location-id: uint }
  {
    name: (string-ascii 50),
    latitude: int,
    longitude: int,
    active: bool
  }
)

;; Authorization functions
(define-public (set-oracle-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get oracle-admin)) err-unauthorized)
    (ok (var-set oracle-admin new-admin))
  )
)

(define-public (authorize-provider (provider principal) (source-type uint))
  (begin
    (asserts! (is-eq tx-sender (var-get oracle-admin)) err-unauthorized)
    (asserts! (or (is-eq source-type source-epa)
                  (is-eq source-type source-waqi)
                  (is-eq source-type source-satellite)) err-invalid-source)
    (ok (map-set authorized-providers
      { provider: provider }
      { authorized: true, source-type: source-type }
    ))
  )
)

(define-public (revoke-provider (provider principal))
  (begin
    (asserts! (is-eq tx-sender (var-get oracle-admin)) err-unauthorized)
    (ok (map-set authorized-providers
      { provider: provider }
      { authorized: false, source-type: u0 }
    ))
  )
)

;; Location management
(define-public (register-location (location-id uint) (name (string-ascii 50)) (lat int) (lon int))
  (begin
    (asserts! (is-eq tx-sender (var-get oracle-admin)) err-unauthorized)
    (ok (map-set location-info
      { location-id: location-id }
      { name: name, latitude: lat, longitude: lon, active: true }
    ))
  )
)

;; Data submission functions
(define-public (submit-pm25-reading (location-id uint) (pm25 uint) (aqi uint) (lat int) (lon int))
  (let
    (
      (provider-info (unwrap! (map-get? authorized-providers { provider: tx-sender }) err-unauthorized))
      (calibrated-pm25 (/ (* pm25 (var-get calibration-factor)) u100))
    )
    (asserts! (get authorized provider-info) err-unauthorized)
    (asserts! (> pm25 u0) err-invalid-data)
    (asserts! (> aqi u0) err-invalid-data)
    
    ;; Store the reading
    (map-set pm25-readings
      { location-id: location-id }
      {
        pm25-value: calibrated-pm25,
        aqi-value: aqi,
        source: (get source-type provider-info),
        timestamp: stacks-block-height,
        block-height: stacks-block-height,
        latitude: lat,
        longitude: lon,
        validated: false
      }
    )
    
    ;; Update counters
    (var-set total-readings (+ (var-get total-readings) u1))
    (ok true)
  )
)

(define-public (submit-aod-data (location-id uint) (aod-value uint) (quality uint))
  (let
    (
      (provider-info (unwrap! (map-get? authorized-providers { provider: tx-sender }) err-unauthorized))
    )
    (asserts! (get authorized provider-info) err-unauthorized)
    (asserts! (is-eq (get source-type provider-info) source-satellite) err-invalid-source)
    (asserts! (> aod-value u0) err-invalid-data)
    
    (ok (map-set aod-data
      { location-id: location-id }
      {
        aod-value: aod-value,
        timestamp: stacks-block-height,
        block-height: stacks-block-height,
        quality-flag: quality
      }
    ))
  )
)

;; Validation and calibration
(define-public (validate-reading (location-id uint))
  (let
    (
      (reading (unwrap! (map-get? pm25-readings { location-id: location-id }) err-location-not-found))
    )
    (asserts! (is-eq tx-sender (var-get oracle-admin)) err-unauthorized)
    
    ;; Mark as validated
    (ok (map-set pm25-readings
      { location-id: location-id }
      (merge reading { validated: true })
    ))
  )
)

(define-public (set-calibration-factor (new-factor uint))
  (begin
    (asserts! (is-eq tx-sender (var-get oracle-admin)) err-unauthorized)
    (asserts! (and (>= new-factor u50) (<= new-factor u200)) err-invalid-data)
    (ok (var-set calibration-factor new-factor))
  )
)

;; Read-only functions
(define-read-only (get-pm25-reading (location-id uint))
  (map-get? pm25-readings { location-id: location-id })
)

(define-read-only (get-aod-data (location-id uint))
  (map-get? aod-data { location-id: location-id })
)

(define-read-only (get-location-info (location-id uint))
  (map-get? location-info { location-id: location-id })
)

(define-read-only (is-data-fresh (location-id uint))
  (match (map-get? pm25-readings { location-id: location-id })
    reading
      (ok (<= (- stacks-block-height (get block-height reading)) max-data-age))
    (err err-location-not-found)
  )
)

(define-read-only (is-provider-authorized (provider principal))
  (match (map-get? authorized-providers { provider: provider })
    provider-info (ok (get authorized provider-info))
    (ok false)
  )
)

(define-read-only (get-total-readings)
  (ok (var-get total-readings))
)

(define-read-only (get-calibration-factor)
  (ok (var-get calibration-factor))
)

(define-read-only (get-oracle-admin)
  (ok (var-get oracle-admin))
)

;; Helper function to convert PM2.5 to AQI (simplified formula)
(define-read-only (pm25-to-aqi (pm25 uint))
  (if (<= pm25 u12)
    (ok (/ (* pm25 u50) u12))
    (if (<= pm25 u35)
      (ok (+ u50 (/ (* (- pm25 u12) u50) u23)))
      (if (<= pm25 u55)
        (ok (+ u100 (/ (* (- pm25 u35) u50) u20)))
        (if (<= pm25 u150)
          (ok (+ u150 (/ (* (- pm25 u55) u50) u95)))
          (if (<= pm25 u250)
            (ok (+ u200 (/ (* (- pm25 u150) u100) u100)))
            (ok (+ u300 (/ (* (- pm25 u250) u100) u100)))
          )
        )
      )
    )
  )
)

