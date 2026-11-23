# Numerical benchmark summary for Professor Wilhelm

We compared Huang k-prototypes, Gower k-prototypes, and Gower + PAM across
96 simulated scenarios with 10 independent repetitions each. All three
methods ran on all 960 datasets, and all 2,880 runs succeeded. We scored
agreement with the generating clusters using the Adjusted Rand Index
(ARI), where 1 represents perfect agreement up to cluster numbering.

**Gower k-prototypes had the highest average ARI** at 0.3694, followed by
Gower + PAM at 0.3587 and Huang at 0.3225. Huang had the most outright
dataset wins, 376, and won 47 of 96 scenarios by mean ARI. The two Gower
methods achieved higher mean ARI on ordinal composition. Huang led on
mean ARI for nominal and mixed compositions.

**Gower + PAM was fastest.** Its mean fitting time was 0.729 seconds,
compared with 13.006 seconds for Gower k-prototypes and 16.080 seconds for
Huang. The mean paired ARI gap between the two Gower methods was 0.0107,
and their median paired gap was zero.

**Overlap was the clearest factor.** Mean ARI across methods was 0.489
at BarOmega 0.01 and 0.211 at 0.10. Each method showed the same direction.
The 10 repetitions show how much results vary with independently simulated
datasets. They also give each scenario a mean over several draws, which
helps distinguish a recurring pattern from a single favorable dataset.

**Next is the visual comparison with Meriam.** Matching dataset and
observation IDs will let us compare the numerical partitions with the
2D views and assess whether the plots preserve the structure used in
clustering. A high ARI alone gives no guarantee of a faithful 2D view.
These are descriptive results from this simulation. Pooled quantile
discretization remains a project implementation assumption.
