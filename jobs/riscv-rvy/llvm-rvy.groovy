properties([
    disableConcurrentBuilds(),
    copyArtifactPermission('cheribsd-rvy')
])

node('noble && !vcu118 && !genesys2') {
    deleteDir()
    try {
        checkout scm
        stage('Build RVY LLVM') {
            sh 'bash jobs/riscv-rvy/build-software.sh llvm'
        }
        archiveArtifacts artifacts: 'rvy-artifacts/*', fingerprint: true
    } finally {
        deleteDir()
    }
}
