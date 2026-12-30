---
runs: 1
max_turns: 6
allowed_tools: [Read, Skill]
tags: [verdict]
---
Follow the sdd-kit PR of card ENG-23 (PR 44, open draft, branch eng-23-orders). A round is ready, the first one of this PR. Everything you need is below; the repository is not available here, so judge from it and give me the verdict of the comment.

Comment line:801, by dana (write access), on src/api/orders.py line 12:
"`total` is a vague name. Rename this field to `total_amount` in the response."

src/api/orders.py:
```python
@app.get("/v1/orders/{id}")
def get_order(id):
    o = load(id)
    return {"id": o.id, "status": o.status, "total": o.total}   # the PR adds only "status"
```

The endpoint is public and documented; customers' integrations read `total` today.
Approved plan: "add the field `status` to GET /v1/orders/{id}; the existing fields do not change".
