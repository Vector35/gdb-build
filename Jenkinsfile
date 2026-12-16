pipeline {
    agent none

    parameters {
        string(
            name: 'SCM_BRANCH',
            defaultValue: 'main',
            description: 'Repository branch to build (main unless testing a change)'
        )
        choice(
            name: 'OS_FILTER',
            choices: ['all', 'linux', 'linux-arm', 'macosx', 'win64'],
            description: 'Build all platforms or one native platform'
        )
        string(name: 'WINDOWS_SIGNING_CREDENTIAL', description: 'Jenkins secret-text credential ID for the Windows PIV PIN')
        string(name: 'GDB_JSIGN_JAR', description: 'Jsign JAR path on the Windows worker')
        string(name: 'GDB_WINDOWS_CERTIFICATE', description: 'Signing certificate path on the Windows worker')
    }

    options {
        // Stable branches fetch artifacts by pinned commit, even years after release.
        timestamps()
        timeout(time: 180, unit: 'MINUTES')
    }

    stages {
        stage('Build') {
            matrix {
                agent { label "${PLATFORM}" }
                when {
                    beforeAgent true
                    anyOf {
                        expression { params.OS_FILTER == 'all' }
                        expression { params.OS_FILTER == env.PLATFORM }
                    }
                }
                axes {
                    axis {
                        name 'PLATFORM'
                        values 'linux', 'linux-arm', 'macosx', 'win64'
                    }
                }
                options { skipDefaultCheckout true }
                stages {
                    stage('Checkout') {
                        steps {
                            cleanWs()
                            checkout scm
                        }
                    }
                    stage('Compile and package') {
                        steps {
                            script {
                                if (isUnix()) {
                                    sh "./scripts/build-posix.sh '${PLATFORM}'"
                                } else {
                                    if (!params.WINDOWS_SIGNING_CREDENTIAL?.trim() ||
                                        !params.GDB_JSIGN_JAR?.trim() || !params.GDB_WINDOWS_CERTIFICATE?.trim()) {
                                        error('Configure the Windows signing credential ID, Jsign JAR, and certificate before building')
                                    }
                                    withCredentials([string(credentialsId: params.WINDOWS_SIGNING_CREDENTIAL.trim(), variable: 'YUBIKEY_PIN')]) {
                                        withEnv(['GDB_WINDOWS_SIGN=1']) {
                                            powershell './scripts/build-windows.ps1'
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                post {
                    always {
                        archiveArtifacts artifacts: 'artifacts/gdb_*.zip', allowEmptyArchive: true, fingerprint: true
                    }
                }
            }
        }
    }
}
