# References and Source Availability

## Supplied research manuscript

Stefan Daniel Tancovici, Shizhen Jia, Marco Mezzavilla, C. Nicolas Barati, and Sundeep Rangan. **Delay–Doppler Synchronization for Distributed Uplink Interference Nulling in LEO Networks.** Supplied manuscript, provided locally as `journal_paper.pdf`.

The supplied PDF does not identify a publication date, venue, DOI, or public manuscript URL. It is not included in this public project repository. The initial plan states its required input/output behavior and mathematics directly, so the grader does not need the PDF to understand the proposed IP.

The principal source locations are Section II-A for the two-branch input model; Section II-B and Figure 1 for acquisition; Equations (6)–(8) for alignment and normalized refinement; Equations (9)–(12) for covariance and noise-normalized cancellation; and Table I / Section IV-A for the simulation settings. Algorithm details not completely specified by the manuscript will be documented as implementation choices, without claiming exact reproduction.

## Official documentation

- [Course project overview](https://sdrangan.github.io/hwdesign/docs/projects/)
- [Final submission and evaluation](https://sdrangan.github.io/hwdesign/docs/projects/final.html)
- [WaveFlow revision used for the FFT wrapper, reference and tool launchers](https://github.com/sdrangan/waveflow/tree/62dd73ce10be718468c48154749d3ccd3647d37c)

- [Course initial-plan instructions](https://sdrangan.github.io/hwdesign/docs/projects/planning.html)
- [Course detailed design guidance](https://sdrangan.github.io/hwdesign/docs/projects/plan.html)
- [Course source repository](https://github.com/sdrangan/hwdesign)
- [Course FPGA part selection](https://sdrangan.github.io/hwdesign/docs/support/amd/fpga_part.html)
- [Course HLS project build](https://sdrangan.github.io/hwdesign/docs/support/amd/vitis_build.html)
- [AMD Vitis HLS guide](https://docs.amd.com/r/en-US/ug1399-vitis-hls)
- [AMD AXI4-Stream interfaces](https://docs.amd.com/r/en-US/ug1399-vitis-hls/AXI4-Stream-Interfaces)
- [LLM grader project guide](https://sdrangan.github.io/llmgrader/docs/student/projects.html)
- [LLM grader dashboard and submission guide](https://sdrangan.github.io/llmgrader/docs/student/dashboard.html)

The original expanded plan was developed against the local `hwdesign_20261118` course snapshot. Links to course files have been converted to public documentation links when packaging this repository; the full course snapshot remains outside the project.
