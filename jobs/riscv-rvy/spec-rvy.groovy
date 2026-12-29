properties([
    disableConcurrentBuilds(),
    copyArtifactPermission('cheribsd-gfe-run-fpga-rvy'),
    parameters([
        string(name: 'CHERIBSD_BUILD', defaultValue: '', trim: true, description: 'Exact cheribsd-rvy build number'),
        string(name: 'SPEC2006_ISO_URL', defaultValue: '', trim: true, description: 'HTTPS URL for the licensed SPEC CPU2006 ISO'),
        string(name: 'SPEC_BENCHMARK', defaultValue: '462.libquantum', trim: true,
               description: 'One SPEC CPU2006 benchmark, for example 462.libquantum')
    ])
])

if (!params.CHERIBSD_BUILD) {
    echo 'Select a CheriBSD build number to build the SPEC bundle.'
    return
}
if (!(params.CHERIBSD_BUILD ==~ /[1-9][0-9]*/)) {
    error('CHERIBSD_BUILD must be a positive build number')
}
if (!params.SPEC2006_ISO_URL?.startsWith('https://')) {
    error('An HTTPS SPEC CPU2006 ISO URL is required')
}
if (!(params.SPEC_BENCHMARK ==~ /[0-9]{3}[.][a-z0-9]+/)) {
    error('Select one SPEC benchmark, for example 462.libquantum')
}

node('noble && !vcu118 && !genesys2') {
    deleteDir()
    try {
        checkout scm
        stage('Fetch matching RVY SDK and sysroot') {
            copyArtifacts projectName: 'cheribsd-rvy', selector: specific(params.CHERIBSD_BUILD),
                          filter: 'rvy-artifacts/rvy-sdk.tar.xz,rvy-artifacts/rvy-sysroot.tar.xz,rvy-artifacts/revisions.txt,rvy-artifacts/boot.sha256',
                          target: 'inputs', flatten: true, fingerprintArtifacts: true
        }
        stage('Build RVY SPEC CPU2006') {
            sh 'bash jobs/riscv-rvy/build-software.sh spec'
        }
        archiveArtifacts artifacts: 'rvy-artifacts/*', fingerprint: true
    } finally {
        deleteDir()
    }
}
