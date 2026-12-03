nextflow.enable.types = true

process REPEATMODELER_REPEATMODELER {
    tag "$id"
    label 'process_high'

    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
?         'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/73/73de531343861190cb13ea6f16e2a3551f42e39955522729752beea763960b46/data'
:         'community.wave.seqera.io/library/repeatmodeler:2.0.9--624f48df666d74a2' }"

    input:
        record(id: String, db: List<Path>)

    output:
        record(id: id, lib: file("*.fa", optional: true))

    topic:
        tuple('repeatmodeler', id, file("*.stk", optional: true)) >> 'additional_results'
        tuple('repeatmodeler', id, file("*.log", optional: true)) >> 'logs'
        tuple("${task.process}", 'repeatmodeler', eval("RepeatModeler --version | sed 's/RepeatModeler version //'")) >> 'versions'

    script:
    def args    = task.ext.args ?: ''
    def prefix  = task.ext.prefix ?: "${id}"
    def db_name = file(db[0]).getBaseName()
    def args_cli = args ? "--args ${args}" : ""
    """
    run_RepeatModeler.sh \\
        --database ${db_name} \\
        --threads ${task.cpus} \\
        --prefix ${prefix} \\
        ${args_cli}

    mv ${db_name}-families.stk  ${prefix}.stk || echo "Could not find stk file"
    mv ${db_name}-rmod.log      ${prefix}.log || echo "Could not find log file"

    if [ -f ${prefix}.fa ]; then
        mv ${db_name}-families.fa ${prefix}.fa
    else
        echo "Could not find families fasta file"
        # making empty file so that the following step can skip the masking
        touch fake.fa
    fi
    """

    stub:
    def prefix  = task.ext.prefix ?: "${id}"
    """
    touch ${prefix}.fa
    touch ${prefix}.stk
    touch ${prefix}.log
    """
}
