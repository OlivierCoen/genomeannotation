nextflow.enable.types = true

include { DOWNLOAD_SRA                              } from '../download_sra'
include { DOWNLOAD_ENA                              } from '../download_ena'

include { SEQTK_SAMPLE as SAMPLE_READS              } from '../../../modules/local/seqtk/sample'

// ----------------------------------------------------------------------------
// DOWNLOAD READS FROM PUBLIC DATABASES
// ----------------------------------------------------------------------------

record ExperimentIDs {
    id: String
    short_read_sra_ids: List<String>
    long_read_sra_ids: List<String>
}

workflow DOWNLOAD_READS {

    take:
    ch_input: Channel<ExperimentIDs>
    read_sampling_size: Float

    main:

    // creating a channel containing unique public ids (SRA / ENA)
    // for both short reads and long reads
    ch_all_sra_ids = ch_input
                        .map { rec -> rec.short_read_sra_ids + rec.long_read_sra_ids }
                        .flatMap{ sra_ids -> sra_ids.toSorted() }
                        .filter{ sra_id -> sra_id != null }
                        .unique()

    // ------------------------------------------------------------------------------------
    // DOWNLOAD SRA DATA
    // ------------------------------------------------------------------------------------

    ch_downloaded_sra = DOWNLOAD_SRA(
        ch_all_sra_ids.filter{ id -> id.startsWith('SR') || id.startsWith('DR') }
    )

    // ------------------------------------------------------------------------------------
    // DOWNLOAD ENA DATA
    // ------------------------------------------------------------------------------------

    ch_downloaded_ena = DOWNLOAD_ENA(
        ch_all_sra_ids.filter{ id -> id.startsWith('ER') }
    )

    // ------------------------------------------------------------------------------------
    // SAMPLE READS
    // ------------------------------------------------------------------------------------

    ch_downloaded_reads = ch_downloaded_sra.mix( ch_downloaded_ena )

    // replacing SRA ID by file simple name (SRR) here because multiple downloaded files may have the same SRA ID
    ch_downloaded_reads = ch_downloaded_reads.map{ rec -> 
        def srr_id = rec.reads[0].simpleName.replaceAll(/_\d+/, '')
        rec + record(srr_id: srr_id)
    }

    if ( read_sampling_size != null ) {

        ch_sampled_reads = SAMPLE_READS(
            ch_downloaded_reads.map { rec -> record(id: rec.srr_id, reads: rec.reads) },
            read_sampling_size
        )
        ch_downloaded_reads = ch_downloaded_reads.join( 
            ch_sampled_reads.map { rec -> record(srr_id: rec.id, reads: rec.reads) }, 
            by: 'srr_id'
        )
    }

    // ------------------------------------------------------------------------------------
    // ASSOCIATE DOWNLOADED READS BACK TO SAMPLE IDS
    // ------------------------------------------------------------------------------------

    // associating back to the corresponding sample IDs
    // TODO: simplify when groupBy can handle records

    ch_downloaded_reads = ch_downloaded_reads.map{ rec -> record(sra_id: rec.id, reads: rec.reads) }

    // SHORT READS
    ch_downloaded_short_reads = ch_input
                                    .flatMap{ // getting all SRA Ids to prepare the join
                                        rec -> rec.short_read_sra_ids.collect{ value -> record(id: rec.id, sra_id: value) }
                                    }
                                    .join(ch_downloaded_reads, by: 'sra_id')
                                    // there may be multiple items by the same sra_id in ch_downloaded_reads (but with different srr ids)
                                    .unique() 
                                    // replacing the experiment SRA ID by the SRR
                                    .map{ rec ->
                                        def read_id = rec.reads[0].simpleName.replaceAll(/_\d+/, '')
                                        tuple(rec.id, record(id: read_id, reads: rec.reads))
                                    }
                                    .groupBy()
                                    .map{ id, records ->  record(id: id, downloaded_short_reads: records) }

    // LONG READS
    ch_downloaded_long_reads = ch_input
                                    .flatMap{ // getting all SRA Ids to prepare the join
                                        rec -> rec.long_read_sra_ids.collect{ value -> record(id: rec.id, sra_id: value) }
                                    }
                                    .join(ch_downloaded_reads, by: 'sra_id')
                                    // replacing the experiment SRA ID by the actual SRR
                                    // changing key: 'reads' -> 'fastq'
                                    .view(tag: 'after_join')
                                    .map{ rec ->
                                        def read_id = rec.reads[0].simpleName
                                        tuple(rec.id, record(id: read_id, fastq: rec.reads[0]))
                                    }
                                    .groupBy()
                                    .map{ id, records ->  record(id: id, downloaded_long_reads: records) }


    ch_input = ch_input
                .join(ch_downloaded_short_reads, by: 'id', remainder: true)
                .join(ch_downloaded_long_reads, by: 'id', remainder: true)

    emit:
    ch_input

}
