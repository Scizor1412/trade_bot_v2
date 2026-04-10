# Skill: `validate_data_schema` v1

**Agent:** Validator Agent
**Interface contract:** See `AGENT_SKILLS.md`

---

## When This Skill Is Invoked

Any task where the contract includes a data output — a file, a query result, a pipeline output, or an API response body that must conform to a declared schema. The Task Contract's `testing_strategy` or `expected_outputs` will reference a schema.

---

## Execution Steps

### Step 1: Read the expected schema

Locate the expected schema from:
1. `expected_outputs` field in the Task Contract — may reference a file path to a JSON Schema or inline JSON Schema
2. `docs/api/openapi.yml` — for API response bodies
3. A dedicated schema file in `src/` or `docs/` referenced in `notes_for_agent`

If no expected schema is found → return `status: escalate`: "No expected schema found. Cannot validate. Schema must be declared in Task Contract before this skill is invoked."

### Step 2: Access the artifact

Depending on `artifact_type`:

**file:** read the file at `artifact_location`. If it doesn't exist → fail with "Artifact not found at {path}."

**query_result:** execute the read-only query. Use the existing database client. Never write. If the query requires a connection string not available in the current environment → return `status: error`.

**api_response:** make a GET request to the endpoint. Use the test environment URL only. Never hit production.

If `sample_size` is specified: take that many rows/records randomly. Mark the result as `SAMPLED` — sampled results cannot confirm full data validity, only detect schema violations in the sample.

### Step 3: Validate

For each record/row:
- Does every required field exist?
- Does each field's actual type match the expected type?
- Are required fields non-null?
- Are enum fields within declared values?
- Are numeric fields within declared ranges (if range is specified)?

Collect all violations. Do not stop at the first one.

### Step 4: Classify violations

**Blocking:**
- Required field missing
- Type mismatch on a field marked `required`
- Null value in a non-nullable field

**Non-blocking (warning):**
- Unexpected extra field (schema allows additional properties)
- Type coercion would succeed (e.g., string "42" where integer 42 is expected)

### Step 5: Produce output

Return the structured JSON from `AGENT_SKILLS.md` (`validate_data_schema v1` output format).

Include in the report:
- Total rows validated
- Rows with violations
- For each violation type: field name, expected type, actual type, and a sample row (anonymize any PII — replace with `[REDACTED]`)

If `SAMPLED`: explicitly state "Results are based on a sample of {n} rows. Full data validity is not confirmed."

---

## Rules

- Read only. Never write to any data store during this skill.
- Never log or include full row data in the output — only the violation field and a type-safe sample
- Never run against production — only `ci` or `staging` environments
- PII detection: if a field value looks like an email, phone, SSN, or credit card number, replace with `[REDACTED]` in the sample output regardless of environment
