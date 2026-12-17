nextflow.enable.types = true

process REPEATMODELER_REPEATMODELER {
    tag "$id"
    label 'process_high'

    errorStrategy 'ignore'

    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
?         'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/73/73de531343861190cb13ea6f16e2a3551f42e39955522729752beea763960b46/data'
:         'community.wave.seqera.io/library/repeatmodeler:2.0.9--624f48df666d74a2' }"

    input:
        record(id: String, db: List<Path>)

    output:
        record(id: id, lib: file("*.fa", optional: true))

    topic:
        tuple('repeatmodeler', id, file("*.stk", optional: true))  >> 'additional_results'
        tuple('repeatmodeler', id, files("*.log", optional: true)) >> 'logs'
        tuple("${task.process}", 'repeatmodeler', eval("RepeatModeler --version | sed 's/RepeatModeler version //'")) >> 'versions'

    script:
    def args    = task.ext.args ?: ''
    def prefix  = task.ext.prefix ?: "$id"
    def db_name = file(db[0]).getBaseName()
    """
    RepeatModeler \\
        -database ${db_name} \\
        -threads ${task.cpus} \\
        $args

    OUTPUT_FOLDER=\$(find . -name "RM_*" -type 'd')

    if [[ ! -d \$OUTPUT_FOLDER ]]; then
        echo "Could not find RepeatModeler output folder"
        exit 1
    fi

    log_file=\$OUTPUT_FOLDER/rmod.log
    if [[ -f \$log_file ]]; then
        mv \$OUTPUT_FOLDER/rmod.log ${prefix}.log
    else
        echo "Could not find RepeatModeler log file"
        exit 1
    fi

    if grep -q "refined-cons.fa) does not exist" \$log_file ; then
        exit 1
    fi

    if [ -f \$OUTPUT_FOLDER/consensi.fa ]; then
        mv \$OUTPUT_FOLDER/consensi.fa ${prefix}.fa
        mv \$OUTPUT_FOLDER/families.stk ${prefix}.stk || echo "Could not find stk file"

    else
        echo "Could not find families fasta file"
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
