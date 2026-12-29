properties([
    disableConcurrentBuilds(),
    copyArtifactPermission('cheribsd-gfe-run-fpga-rvy,spec-rvy'),
    parameters([
        string(name: 'LLVM_BUILD', defaultValue: '', trim: true, description: 'Exact llvm-rvy build number')
    ])
])

if (!params.LLVM_BUILD) {
    currentBuild.result = 'NOT_BUILT'
    echo 'Select an LLVM build number to build CheriBSD and OpenSBI.'
    return
}
if (!(params.LLVM_BUILD ==~ /[1-9][0-9]*/)) {
    error('LLVM_BUILD must be a positive build number')
}

node('noble && !vcu118 && !genesys2') {
    deleteDir()
    try {
        checkout scm
        stage('Fetch RVY LLVM') {
            copyArtifacts projectName: 'llvm-rvy', selector: specific(params.LLVM_BUILD),
                          filter: 'rvy-artifacts/rvy-sdk.tar.xz,rvy-artifacts/llvm-revisions.txt',
                          target: 'inputs', flatten: true, fingerprintArtifacts: true
        }
        stage('Build RVY CheriBSD and GFE OpenSBI') {
            sh 'bash jobs/riscv-rvy/build-software.sh cheribsd'
        }
        archiveArtifacts artifacts: 'rvy-artifacts/*', fingerprint: true
    } finally {
        deleteDir()
    }
}
