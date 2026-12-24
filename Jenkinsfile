pipeline {
  agent any

  options {
    disableConcurrentBuilds()
    skipDefaultCheckout()
    timestamps()
    timeout(time: 6, unit: 'MINUTES')
  }

  stages {
    stage('Checkout') {
      steps {
        checkout scm
      }
    }

    stage('Build and publish') {
      steps {
        script {
          env.RELEASE_IMAGE = "${env.IMAGE_REPOSITORY}:${env.GIT_COMMIT}"
        }
        sh '''
          set -eu
          test -n "$IMAGE_REPOSITORY"
          docker build --pull -t "$RELEASE_IMAGE" .
          docker push "$RELEASE_IMAGE"
        '''
      }
    }

    stage('Deploy') {
      steps {
        sh '''
          set -eu
          kubectl -n tasktracker set image deployment/tasktracker web="$RELEASE_IMAGE"
          kubectl -n tasktracker rollout status deployment/tasktracker --timeout=180s
        '''
      }
    }
  }
}
