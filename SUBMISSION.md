# Hardware Design submissions

## Final project

The [final project directory](final/README.md) contains the four implemented blocks. Use this link and reading guide for the [final assignment](https://sdrangan.github.io/hwdesign/docs/projects/final.html).

```text
https://github.com/Shizhen-Jia/mixed_training_receiver_flow/tree/main/final

Start with final/README.md. See plans/modules.md for the architecture and
blocks/*/README.md for interfaces. The M03 to M06 replay test connects the
two synthesized kernels. See results/README.md for goals and measurements
and results/evidence.md for the corresponding simulation and synthesis reports.
REPRODUCE.md explains how to rerun the tests.
```

## Earlier project outline

The remaining sections document the original [initial plan](plans/initial_plan.md) assignment for SJ00425.

### Initial plan link

The project repository is [Shizhen-Jia/mixed_training_receiver_flow](https://github.com/Shizhen-Jia/mixed_training_receiver_flow).

Paste the following link into the grader's answer field.

```text
https://github.com/Shizhen-Jia/mixed_training_receiver_flow/blob/main/plans/initial_plan.md
```

Before grading, push the local plan to the repository's `main` branch and confirm that the repository is **public**. Sign out of GitHub or use a private browser window to verify that you can read the [plan file](https://github.com/Shizhen-Jia/mixed_training_receiver_flow/blob/main/plans/initial_plan.md). The link above is the intended submission URL. Confirm both the push and public access before using it.

### Initial plan grading and submission

1. Open the course's [LLM grader](https://llmgrader-e6o7.onrender.com/c/hwdesign/) and select the **Project Outline** question.
2. Keep the high-reasoning model preselected for the question and set the timeout to **at least 100 seconds**.
3. Paste the full GitHub URL for the plan into the answer field, select **Grade**, and review the feedback. If you revise the plan, push your changes before grading it again.
4. Follow the [dashboard submission instructions](https://sdrangan.github.io/llmgrader/docs/student/dashboard.html) to download the submission ZIP. Check the current requirements on the course page and upload the ZIP to the corresponding Gradescope assignment.

Creating the local file, pushing it to GitHub, and grading it are preliminary steps. The Gradescope upload completes the submission. Keep account credentials and grading receipts out of this guide. If you need to store them locally, Git ignores the `.local/` and `submission/` directories.

## Where to Find Each Requirement from the Screenshot

| Requirement | Where to find it |
|---|---|
| GitHub repository and plan link | The links above point to the repository and to `plans/initial_plan.md` on `main`. Verify the push and public access before grading. |
| Project team | Section 1 of the plan lists SJ00425 as the sole contributor. |
| IP definition, mathematical formulation, and rationale for hardware acceleration | Section 2 of the plan. |
| Submodules and division of work between the processing system (PS) and programmable logic (PL) | Module table in Section 3. |
| AXI4-Stream, FIFOs, shared memory, and the data each interface carries | Interface table in Section 3. |
| Comparison of two or three architecture options | Options A, B, and C in Section 3. |
| Modular design | The breakdown of M03 into submodules, the M04 reductions, M06, and the separate control and replay modules. |

List only the people who actually contributed. All performance figures in the initial plan are labeled as preliminary design budgets. The plan makes no claim of measured hardware performance.
