# 모두몰 ER 다이어그램

## 원천 테이블 관계

```mermaid
erDiagram
    customers ||--o{ orders : "주문"
    customers ||--o{ events : "웹 행동"
    orders ||--o{ order_items : "주문 상품"
    products ||--o{ order_items : "판매"
    customers {
        STRING customer_id PK
        STRING name
        STRING country "NULL 1명"
        DATE signup_date
        STRING grade "Gold Silver Bronze, NULL 1명"
    }
    orders {
        STRING order_id PK
        STRING customer_id FK
        DATE order_date
        STRING status "Paid Shipped Placed Cancelled Returned"
        DECIMAL amount "취소 주문은 NULL"
    }
    order_items {
        STRING order_id FK
        STRING product_id FK
        INT64 quantity
        DECIMAL unit_price
    }
    products {
        STRING product_id PK
        STRING product_name
        STRING category
        DECIMAL price "정가"
    }
    events {
        INT64 event_id PK
        STRING customer_id FK
        STRING event_type "visit view add_to_cart purchase"
        STRING page
        TIMESTAMP event_at
    }
```

## 원천 → 데이터 마트 → 분석 질문

```mermaid
flowchart LR
    subgraph SRC["원천 테이블 · schema.sql"]
        C[customers]
        O[orders]
        OI[order_items]
        PR[products]
        E[events]
    end
    subgraph MART["데이터 마트 · marts.sql"]
        CM[customer_mart<br/>고객 1명 = 1행]
        PM[product_mart<br/>상품 1개 = 1행]
        MM[monthly_mart<br/>월 1개 = 1행]
    end
    C --> CM
    O --> CM
    E --> CM
    PR --> PM
    OI --> PM
    O --> PM
    O --> MM
    E --> MM
    MM --> Q1[Q1 월별 성장]
    MM --> Q2[Q2 첫 구매·재구매]
    PM --> Q3[Q3 카테고리·단가]
    CM --> Q4[Q4 회원 등급]
    O --> Q5[Q5 웹 추적 주문]
    E --> Q5
```
