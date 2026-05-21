configfile: "config.yaml"

from pathlib import Path

# ------------------------------------------------------------------------------
# Configuration
# ------------------------------------------------------------------------------

STAN_FILE = config["stan_file"]
MODEL_NAME = config.get("model_name", Path(STAN_FILE).stem)

RAW_DATA = config["raw_data"]          # list of raw input files
N_SUPERCHAINS = int(config["n_superchains"])
CHAINS_PER_SUPER = int(config["chains_per_superchain"])
N_CHAINS = N_SUPERCHAINS * CHAINS_PER_SUPER

SEED = int(config["seed"])

ITER_WARMUP = int(config["iter_warmup"])
ITER_SAMPLING = int(config["iter_sampling"])
REFRESH = int(config["refresh"])

# ------------------------------------------------------------------------------
# Derived paths
# ------------------------------------------------------------------------------

DATA_RDS = f"results/data/{MODEL_NAME}.RDS"
EXE_FILE = f"results/model/{MODEL_NAME}"
INIT_RDS = f"results/init/{MODEL_NAME}_pathfinder_inits.RDS"

def chain_fit(chain):
    return f"results/fits/chain_{chain:04d}.RDS"

def chain_super(chain):
    return (chain - 1) // CHAINS_PER_SUPER + 1

CHAIN_FITS = [chain_fit(c) for c in range(1, N_CHAINS + 1)]

SUPERCHAIN_IDS = [(chain_super(c)) for c in range(1, N_CHAINS + 1)]


# ------------------------------------------------------------------------------
# Workflow
# ------------------------------------------------------------------------------

# ------------------------------------------------------------------------------
# 1. Prepare data
# ------------------------------------------------------------------------------

rule prep_data:
    input:
        raw=RAW_DATA
    output:
        data=DATA_RDS
    params:
        seed=SEED
    script:
        "scripts/prep_data.R"


# ------------------------------------------------------------------------------
# 2. Compile Stan model
# ------------------------------------------------------------------------------

rule compile_model:
    input:
        stan=STAN_FILE
    output:
        exe=EXE_FILE
    script:
        "scripts/compile_model.R"


# ------------------------------------------------------------------------------
# 3. One Pathfinder run ->  all superchain inits
# ------------------------------------------------------------------------------

rule make_init:
    input:
        data=DATA_RDS,
        exe=EXE_FILE
    output:
        init=INIT_RDS
    params:
        n_superchains=N_SUPERCHAINS,
        seed=SEED
    script:
        "scripts/make_init.R"


# ------------------------------------------------------------------------------
# 4. One chain per job
# ------------------------------------------------------------------------------

rule fit_model:
    input:
        data=DATA_RDS,
        exe=EXE_FILE,
        init=INIT_RDS
    output:
        fit="results/fits/chain_{chain}.RDS"
    params:
        chain_id=lambda wc: int(wc.chain),
        superchain_id=lambda wc: chain_super(int(wc.chain)),
        seed=lambda wc: SEED + int(wc.chain),
        iter_warmup=ITER_WARMUP,
        iter_sampling=ITER_SAMPLING,
        refresh=REFRESH
    wildcard_constraints:
        chain=r"\d+"
    script:
        "scripts/fit_model.R"


# ------------------------------------------------------------------------------
# 5. Join fits + attach superchain IDs
# ------------------------------------------------------------------------------

rule join_fits:
    input:
        fits=CHAIN_FITS
    output:
        draws=f"results/joined/{MODEL_NAME}_draws.RDS"
    params:
        superchain_ids=SUPERCHAIN_IDS,
        n_superchains=N_SUPERCHAINS,
        chains_per_superchain=CHAINS_PER_SUPER
    script:
        "scripts/join_fits.R"

# ------------------------------------------------------------------------------
# 5. Diagnose fit
# ------------------------------------------------------------------------------
rule diagnose_fit:
    input:
        fit=f"results/joined/{MODEL_NAME}_draws.RDS"
    output:
        summary=f"results/summary/{MODEL_NAME}_summary.RDS"
    script:
        "scripts/diagnose_fit.R"
