pipeline {
    agent any
    stages {
        stage('Setup') {
            steps {
                sh 'python3 -m venv .venv && . .venv/bin/activate && pip install -r requirements.txt -r requirements-dev.txt'
            }
        }
        stage('Lint') {
            steps {
                sh '. .venv/bin/activate && ruff check .'
            }
        }
        stage('Test') {
            steps {
                sh '. .venv/bin/activate && pytest'
            }
        }
    }
}