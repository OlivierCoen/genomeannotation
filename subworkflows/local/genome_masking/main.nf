nextflow.enable.types = true

include { RED                                                       } from '../../../modules/local/red'

include { REPEATMODELER_BUILDDATABASE as BUILDDATABASE              } from '../../../modules/local/repeatmodeler/builddatabase'
include { REPEATMODELER_REPEATMODELER as REPEATMODELER              } from '../../../modules/local/repeatmodeler/repeatmodeler'
include { REPEATMASKER_REPEATMASKER   as REPEATMASKER               } from '../../../modules/local/repeatmasker/repeatmasker'

include { FAMDB_DOWNLOAD_DFAM                                        } from '../../../modules/local/famdb/download_db'
include { EARLGREY_EARLGREY as EARLGREY                             } from '../../../modules/local/earlgrey/earlgrey'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

record Genome {
    id: String
    taxid_lineage: Integer
    fasta: Path
}

workflow GENOME_MASKING {

    take:
    ch_input: Channel<Genome>
    genome_masker: String
    dfam_db: String

    main:

    ch_cannot_be_masked = channel.empty()

    if ( genome_masker == "red" ) {

        ch_masked = RED( ch_input )

    } else if ( genome_masker == "repeatmasker" ) {

        ch_rmodeler_db = BUILDDATABASE( ch_input )

        ch_rmodeler_out = REPEATMODELER( ch_rmodeler_db )

        // replacing empty libraries by null
        ch_rmodeler_out = ch_rmodeler_out.map{ rec ->
            if ( rec.lib.splitFasta(limit: 1).size() == 0 ) {
                rec + record(lib: null)
            } else {
                rec
            }
        }

        // sometimes repeat modeler does not find families
        // logging this so that users are aware of this
        ch_rmodeler_db
            .join(ch_rmodeler_out, by: 'id', remainder: true)
            .map { rec ->
                if (rec.lib == null ) {
                    log.warn("RepeatModeler did not find any families for sample ${rec.id}. Skipping masking of this sample.")
                }
            }

        ch_main = ch_input.join( ch_rmodeler_out, by: 'id' )

        ch_can_be_masked    = ch_main.filter{ rec -> rec.lib != null }
        ch_cannot_be_masked = ch_main.filter{ rec -> rec.lib == null }

        ch_masked = REPEATMASKER( ch_can_be_masked )

    } else if ( genome_masker == "earlgrey" ) {

        if ( dfam_db ) {

            ch_dfam_db = channel.fromPath( dfam_db, checkIfExists: true )

            ch_main = ch_input
                        .combine( ch_dfam_db )
                        .map { rec, db -> rec + record(dfam_db: db) }

        } else {

            // downloading dfam db components related to the ptovided taxid
            ch_dfam_db = FAMDB_DOWNLOAD_DFAM(
                ch_input.map { rec -> record(taxid: rec.taxid, taxid_lineage: rec.taxid_lineage) }.unique()
            )

            ch_main = ch_input.join( ch_dfam_db, by: 'taxid' )

        }

        ch_masked = EARLGREY( ch_main )

    }

    // remainder: true recovers samples for which masking was not possible
    // in such cases, the genome used in the subsequent steps is the unmasked genome
    ch_masked = ch_input
                .join( ch_masked, by: 'id', remainder: true )
                .map{ rec ->
                    // storing the unmasked version
                    rec = rec + record(unmasked_fasta: rec.fasta)
                    if ( rec.softmasked ) {
                        // replace the 'softmasked' field name by 'fasta'
                        rec = rec.subMap(rec.keySet() - ['softmasked']) + record(fasta: rec.softmasked)
                    }
                    rec
                }

    // records in ch_masked may have additional fields (like repeats_gff)
    // but these fields should not be used inside the workflow
    emit:
    masked  = ch_masked.mix( ch_cannot_be_masked )

}
