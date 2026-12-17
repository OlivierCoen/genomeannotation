nextflow.enable.types = true

include { BRAKER3          } from '../braker3'
include { HELIXER          } from '../helixer'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

record Mapping {
    bam: Path
    bai: Path
}

record Input {
    id: String
    species: String
    fasta: Path
    proteins_fasta: Path
    short_read_mappings: List<Mapping>
    long_read_mappings: List<Mapping>
    tsebra_gtfs: List<Path>
    tsebra_hintsfiles: List<Path>
}


workflow STRUCTURAL_ANNOTATION {

    take:
    ch_input: Channel<Input>
    structural_annotator: String

    main:

    if ( structural_annotator == "braker3" ) {

        ch_annotated = BRAKER3( ch_input )

    } else if ( structural_annotator == "helixer" ) {

        ch_annotated = HELIXER( ch_input )

    }

    emit:
    ch_annotated

}
