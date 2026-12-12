pipeline {
    agent any
    options {
        skipDefaultCheckout()
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '20'))
        timeout(time: 35, unit: 'MINUTES')
    }
    environment {
        TEST_REPO = 'https://github.com/Nash0017/FA23BDS056-TaskTracker-Tests.git'
        APP_URL = 'http://56.228.90.168:3000'
    }
    stages {
        stage('Checkout') {
            steps {
                deleteDir()
                checkout scm
                script {
                    env.APP_COMMIT = sh(script: 'git rev-parse --short HEAD', returnStdout: true).trim()
                    env.COMMIT_EMAIL = sh(script: 'git show -s --format=%ae HEAD', returnStdout: true).trim()
                    env.COMMIT_AUTHOR = sh(script: 'git show -s --format=%an HEAD', returnStdout: true).trim()
                    echo "Building application commit ${env.APP_COMMIT} by ${env.COMMIT_AUTHOR}"
                }
            }
        }
        stage('Build') {
            steps {
                withCredentials([string(credentialsId: 'tasktracker-db-password', variable: 'TASKTRACKER_DB_PASSWORD')]) {
                    sh '''
                        docker compose --project-name tasktracker up -d --build
                        for attempt in $(seq 1 40); do
                            if curl --fail --silent --max-time 4 http://127.0.0.1:3000/health; then
                                printf '\nTaskTracker is ready.\n'
                                exit 0
                            fi
                            sleep 3
                        done
                        docker compose --project-name tasktracker ps
                        docker compose --project-name tasktracker logs app
                        exit 1
                    '''
                }
            }
        }
        stage('Test') {
            steps {
                dir('tests') {
                    git branch: 'main', url: env.TEST_REPO
                    sh '''
                        mkdir -p target "$HOME/.m2/tasktracker"
                        docker build --tag tasktracker-selenium:local .
                        docker run --rm --init --network host \
                            --user "$(id -u):$(id -g)" \
                            --volume "$PWD/target:/suite/target" \
                            --volume "$HOME/.m2/tasktracker:/cache" \
                            --env HOME=/tmp \
                            --env MAVEN_OPTS="-Xmx256m -Duser.home=/tmp" \
                            --env BASE_URL=http://127.0.0.1:3000 \
                            tasktracker-selenium:local \
                            mvn -B -Dmaven.repo.local=/cache test
                    '''
                }
            }
            post {
                always {
                    script {
                        def counts = junit allowEmptyResults: true, testResults: 'tests/target/surefire-reports/*.xml'
                        env.TEST_COUNTS = "Total: ${counts.totalCount}, passed: ${counts.passCount}, failed: ${counts.failCount}, skipped: ${counts.skipCount}"
                        echo env.TEST_COUNTS
                    }
                    archiveArtifacts artifacts: 'tests/target/tasktracker.png', allowEmptyArchive: true
                }
            }
        }
    }
    post {
        always {
            script {
                def recipient = env.COMMIT_EMAIL ?: ''
                if (!(recipient ==~ /[^\s,@<>;]+@[^\s,@<>;]+\.[^\s,@<>;]+/)) {
                    echo 'The application commit has no valid single email address.'
                } else if (recipient.toLowerCase().endsWith('@users.noreply.github.com')) {
                    echo 'The application commit uses a GitHub no-reply address. Delivery requires an email address that can receive mail.'
                } else {
                    emailext(
                        to: recipient,
                        subject: "TaskTracker build #${env.BUILD_NUMBER} - ${currentBuild.currentResult}",
                        mimeType: 'text/plain',
                        body: """Hello ${env.COMMIT_AUTHOR},

TaskTracker Selenium results for application commit ${env.APP_COMMIT}
Build: ${currentBuild.currentResult}
${env.TEST_COUNTS ?: 'The Selenium stage did not publish any results.'}
Jenkins run: ${env.BUILD_URL}
Application: ${env.APP_URL}
"""
                    )
                }
            }
        }
    }
}
