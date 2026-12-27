# Tomato Ads Intelligence

An end-to-end restaurant advertising analytics platform designed to evaluate campaign performance, advertising effectiveness, and business growth using data analytics and AI.

## Project Overview

Tomato Ads Intelligence helps analyse restaurant advertising data and convert it into actionable business insights. The platform combines data engineering, SQL analytics, interactive dashboards, incrementality analysis, and an AI-powered analyst.

## Key Features

### 1. Advertising Analytics
- Restaurant sales and delivered GMV analysis.
- Advertising spend and campaign performance tracking.
- Click-through rate (CTR), conversion rate, and attributed ROAS.
- City, restaurant, and campaign-level performance insights.

### 2. AI-Powered Analyst
- Natural-language questions converted into SQL queries.
- AI-generated analytical answers and visualisations.
- Semantic metric definitions and SQL safety validation.
- Read-only database access.

### 3. Incrementality Analysis
- Staggered campaign rollout analysis.
- Difference-in-differences analysis.
- Two-way fixed-effects regression.
- Pre-trend assessment and confidence intervals.

### 4. Business Intelligence
- Interactive executive dashboard.
- Restaurant-facing performance dashboard.
- Week 21 root-cause investigation.
- Pricing and targeting recommendations.

## Technology Stack

| Area | Technologies |
|---|---|
| Programming | Python |
| Database | PostgreSQL |
| Analytics | SQL, Pandas, NumPy |
| Dashboards | Streamlit |
| Backend API | FastAPI |
| AI | Google Gemini API |
| SQL Safety | SQLGlot |
| Visualisation | Plotly |

## Project Structure

```text
tomato-ads-intelligence/
├── backend/
│   ├── analytics/
│   ├── ingestion/
│   ├── validation/
│   └── regression scripts
├── dashboard/
│   ├── app.py
│   ├── ai_dashboard.py
│   ├── restaurant_dashboard.py
│   ├── api.py
│   ├── ai_analyst.py
│   ├── database.py
│   ├── metrics.yaml
│   └── sql_safety.py
├── data/
│   └── raw/                 # Local dataset, not included
├── docs/
├── evaluation/
├── notebooks/
├── sql/
│   ├── raw/
│   ├── staging/
│   ├── mart/
│   ├── business_questions.sql
│   ├── m3_incrementality.sql
│   └── m4_root_cause.sql
├── tests/
├── .gitignore
├── requirements.txt
└── README.md
```

## Setup Instructions

1. Clone the repository:

```bash
git clone https://github.com/SG9822/tomato-ads-intelligence.git
cd tomato-ads-intelligence
```

2. Create and activate a virtual environment.

3. Install dependencies:

```bash
pip install -r requirements.txt
```

4. Configure PostgreSQL and the required environment variables locally using a `.env` file.

5. Prepare the authorised project dataset and execute the SQL scripts in the documented order.

6. Start the required Streamlit dashboard or FastAPI service.

## Data and Security

The original buildathon dataset is not included in this public repository. Database credentials, API keys, environment files, and local virtual environments are excluded.

## Project Objective

To help restaurant businesses understand advertising performance, evaluate genuine incremental returns, identify operational issues, and make better data-driven decisions.

---

**Project:** Tomato Ads Intelligence  
**Repository:** https://github.com/SG9822/tomato-ads-intelligence