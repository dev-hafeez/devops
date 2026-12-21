// =============================================================================
// DevOps Semester Project — Jenkins declarative pipeline (PART C)
// -----------------------------------------------------------------------------
// Pipeline order (shared convention):
//   checkout -> SonarQube scan -> build images -> Trivy scan (fail CRITICAL)
//   -> tests (backend unit + UI; fail pipeline) -> push Docker Hub + ECR
//   -> deploy (SSH to EC2 / kubectl apply, gated by the DEPLOY parameter)
//
// MONITORING IS SEPARATE FROM CI/CD:
//   This pipeline must NOT deploy, restart, or reconfigure Prometheus/Grafana.
//   Monitoring runs independently via docker-compose.monitoring.yml
//   (Prometheus :9090, Grafana :3000) so observability survives app deploys
//   and a broken deploy cannot blind the team. See monitoring/README.md.
//
// Jenkins setup required before first run (Manage Jenkins):
//   Plugins: Pipeline, Git, Docker Pipeline (optional), SonarQube Scanner,
//            Credentials Binding, JUnit, HTML Publisher (optional, for reports),
//            SSH Agent (optional, if you prefer sshagent over a key file).
//   SonarQube server: Configure System -> SonarQube servers -> name it
//            "SonarQube" (must match withSonarQubeEnv below), server URL
//            http://sonarqube:9000 (compose service) or http://localhost:9000,
//            authentication token from the `sonar-token` credential.
//   Credentials (Manage Credentials -> global):
//     dockerhub-creds : Username with password (Docker Hub user + access token)
//     sonar-token     : Secret text (SonarQube user token)
//     aws-access-key  : Secret text (AWS access key id)       [optional, ECR]
//     aws-secret-key  : Secret text (AWS secret access key)   [optional, ECR]
//     ec2-ssh-key     : SSH Username with private key (user e.g. ubuntu/ec2-user)
//   Global environment variables (or edit the defaults below):
//     DOCKERHUB_USERNAME, AWS_ACCOUNT_ID, AWS_REGION, EC2_HOST
//   Jenkins host port convention: 8081 (app frontend stays on 8080).
//
// Hosting / registry notes (Abdul's setup):
//   Repo: github.com/dev-hafeez/devops-semester-project (not pushed by CI setup).
//   Docker Hub is the PRIMARY registry — DOCKERHUB_USERNAME stays a variable/
//   secret (username not hardcoded); ECR is alternative/optional and is only
//   pushed to when AWS_ACCOUNT_ID/AWS_REGION are configured.
//   Free-tier EC2: app/CI host m7i-flex.large (8 GiB RAM), separate monitoring
//   host t3.small. On the 8 GiB host Jenkins + SonarQube + app + Docker builds
//   compete for RAM: give Jenkins ~2 GiB heap (JAVA_OPTS=-Xmx2g), SonarQube
//   ~2-3 GiB (SONAR_ES_BOOTSTRAP_CHECKS_DISABLE=true, embedded ES heap capped),
//   set container mem_limit/cpus in docker-compose.ci.yml, add 2-4 GiB swap,
//   and avoid running SonarQube analysis + Trivy + Playwright simultaneously
//   if the host starts swapping/OOM-killing. Monitoring stays on its own host.
// =============================================================================

pipeline {
    agent any

    parameters {
        booleanParam(name: 'DEPLOY', defaultValue: false,
                     description: 'Deploy after a successful push (gated; off by default)')
        choice(name: 'DEPLOY_TARGET', choices: ['minikube', 'compose', 'ecs'],
               description: 'Where to deploy when DEPLOY=true')
    }

    options {
        timestamps()
        disableConcurrentBuilds()
        timeout(time: 60, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '20'))
    }

    environment {
        // Image naming convention (shared across Jenkins, GitHub Actions, k8s):
        //   ${DOCKERHUB_USERNAME}/devops-frontend:${IMAGE_TAG}
        //   ${DOCKERHUB_USERNAME}/devops-backend:${IMAGE_TAG}
        //   ${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/devops-frontend|backend
        // Tag = git short SHA, plus a moving `latest` tag.
        DOCKERHUB_USERNAME = "${env.DOCKERHUB_USERNAME ?: 'your-dockerhub-username'}"
        AWS_ACCOUNT_ID     = "${env.AWS_ACCOUNT_ID ?: ''}"
        AWS_REGION         = "${env.AWS_REGION ?: 'us-east-1'}"
        EC2_HOST           = "${env.EC2_HOST ?: ''}"
        FRONTEND_IMAGE     = "${DOCKERHUB_USERNAME}/devops-frontend"
        BACKEND_IMAGE      = "${DOCKERHUB_USERNAME}/devops-backend"
        ECR_REGISTRY       = "${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
        // Credential placeholders — values live in Jenkins, never in this file.
        DOCKERHUB_CREDS    = credentials('dockerhub-creds')
        SONAR_TOKEN        = credentials('sonar-token')
        // AWS / EC2 credentials are bound only in the stages that need them
        // (withCredentials below) so they are not exposed pipeline-wide.
        BASE_URL           = 'http://localhost:8080'
    }

    stages {

        stage('Checkout') {
            steps {
                checkout scm
                script {
                    env.IMAGE_TAG = sh(script: 'git rev-parse --short HEAD',
                                       returnStdout: true).trim()
                    echo "Image tag (git short SHA): ${env.IMAGE_TAG}"
                }
            }
        }

        stage('SonarQube Analysis') {
            steps {
                // Requires the SonarQube Scanner plugin + a server named
                // "SonarQube" in global config. Runs the official scanner
                // image so no scanner install is needed on the agent.
                // Config: sonar-project.properties in the repo root.
                withSonarQubeEnv('SonarQube') {
                    sh '''
                        docker run --rm --network host \
                          -e SONAR_HOST_URL="$SONAR_HOST_URL" \
                          -e SONAR_TOKEN="$SONAR_TOKEN" \
                          -v "$PWD:/usr/src" -w /usr/src \
                          sonarsource/sonar-scanner-cli:latest \
                          -Dsonar.projectKey=devops-semester-project
                    '''
                }
                // Optional quality gate (needs a SonarQube webhook back to
                // Jenkins: <jenkins>/sonarqube-webhook/). Uncomment to enforce:
                // timeout(time: 5, unit: 'MINUTES') {
                //     waitForQualityGate abortPipeline: true
                // }
            }
        }

        stage('Build Images') {
            steps {
                sh '''
                    docker build -t "$FRONTEND_IMAGE:$IMAGE_TAG" -t "$FRONTEND_IMAGE:latest" ./frontend
                    docker build -t "$BACKEND_IMAGE:$IMAGE_TAG"  -t "$BACKEND_IMAGE:latest"  ./backend
                '''
            }
        }

        stage('Trivy Scan') {
            steps {
                // DevSecOps gate: fail the pipeline on any CRITICAL finding.
                // Reports are written to trivy-*.txt and archived in `post`.
                // Accepted findings go in .trivyignore (one CVE per line,
                // with a justification comment) — never blanket-ignore.
                sh '''
                    mkdir -p reports
                    for img in "$FRONTEND_IMAGE:$IMAGE_TAG" "$BACKEND_IMAGE:$IMAGE_TAG"; do
                      name=$(echo "$img" | tr '/:' '__')
                      docker run --rm \
                        -v /var/run/docker.sock:/var/run/docker.sock \
                        -v "$PWD/reports:/reports" \
                        aquasec/trivy:latest image \
                          --severity CRITICAL \
                          --exit-code 1 \
                          --format table \
                          --output "/reports/trivy-${name}.txt" \
                          "$img"
                    done
                '''
            }
        }

        stage('Backend Tests') {
            steps {
                // Unit tests inside the exact image that will be pushed.
                // (Equivalent local run: cd backend && npm test)
                sh '''
                    docker run --rm "$BACKEND_IMAGE:$IMAGE_TAG" npm test
                '''
            }
        }

        stage('UI Tests') {
            steps {
                // Start the app stack (frontend :8080, backend :4000, db),
                // wait for health, then run Playwright in the official image
                // (browsers preinstalled). --network host lets the test
                // container reach http://localhost:8080 on Linux agents;
                // on other setups set BASE_URL to the frontend service name.
                // NOTE: only docker-compose.yml is started here. Monitoring
                // (docker-compose.monitoring.yml) is deliberately NOT touched.
                sh '''
                    docker compose -f docker-compose.yml up -d --build
                    echo "Waiting for backend http://localhost:4000/health ..."
                    for i in $(seq 1 30); do
                      curl -sf http://localhost:4000/health && break
                      sleep 2
                    done
                    curl -sf http://localhost:4000/health
                    echo "Waiting for frontend http://localhost:8080 ..."
                    for i in $(seq 1 30); do
                      curl -sf http://localhost:8080 >/dev/null && break
                      sleep 2
                    done
                    curl -sf http://localhost:8080 >/dev/null

                    docker run --rm --network host \
                      -e BASE_URL=http://localhost:8080 \
                      -e CI=true \
                      -v "$PWD/tests/playwright:/work" -w /work \
                      mcr.microsoft.com/playwright:v1.49.0-jammy \
                      sh -c "npm install --no-audit --no-fund && npx playwright test"
                '''
            }
            post {
                always {
                    sh 'docker compose -f docker-compose.yml down -v || true'
                }
            }
        }

        stage('Push Images') {
            steps {
                // Docker Hub (always)
                sh '''
                    echo "$DOCKERHUB_CREDS_PSW" | docker login -u "$DOCKERHUB_CREDS_USR" --password-stdin
                    docker push "$FRONTEND_IMAGE:$IMAGE_TAG"
                    docker push "$FRONTEND_IMAGE:latest"
                    docker push "$BACKEND_IMAGE:$IMAGE_TAG"
                    docker push "$BACKEND_IMAGE:latest"
                    docker logout || true
                '''
                // Amazon ECR (only when AWS variables are configured)
                script {
                    if (env.AWS_ACCOUNT_ID?.trim()) {
                        withCredentials([
                            string(credentialsId: 'aws-access-key', variable: 'AWS_ACCESS_KEY_ID'),
                            string(credentialsId: 'aws-secret-key', variable: 'AWS_SECRET_ACCESS_KEY')
                        ]) {
                            sh '''
                                aws ecr get-login-password --region "$AWS_REGION" \
                                  | docker login --username AWS --password-stdin "$ECR_REGISTRY"
                                for svc in frontend backend; do
                                  docker tag "${DOCKERHUB_USERNAME}/devops-${svc}:$IMAGE_TAG" \
                                             "$ECR_REGISTRY/devops-${svc}:$IMAGE_TAG"
                                  docker tag "${DOCKERHUB_USERNAME}/devops-${svc}:latest" \
                                             "$ECR_REGISTRY/devops-${svc}:latest"
                                  docker push "$ECR_REGISTRY/devops-${svc}:$IMAGE_TAG"
                                  docker push "$ECR_REGISTRY/devops-${svc}:latest"
                                done
                                docker logout "$ECR_REGISTRY" || true
                            '''
                        }
                    } else {
                        echo 'AWS_ACCOUNT_ID not set — skipping ECR push.'
                    }
                }
            }
        }

        stage('Deploy') {
            // Gated: only when the DEPLOY parameter is explicitly true.
            // Deploys the APP only — monitoring is separate from CI/CD and
            // is never deployed/restarted by this pipeline.
            when { expression { return params.DEPLOY } }
            steps {
                script {
                    if (params.DEPLOY_TARGET == 'minikube') {
                        // Assumes kubectl on the agent points at the target
                        // cluster (minikube locally, or EKS/EC2 via kubeconfig).
                        sh '''
                            kubectl set image deployment/frontend \
                              frontend="$FRONTEND_IMAGE:$IMAGE_TAG"
                            kubectl set image deployment/backend \
                              backend="$BACKEND_IMAGE:$IMAGE_TAG"
                            kubectl rollout status deployment/frontend --timeout=180s
                            kubectl rollout status deployment/backend  --timeout=180s
                        '''
                    } else if (params.DEPLOY_TARGET == 'compose') {
                        // SSH to EC2 and roll the app compose stack only.
                        // docker-compose.monitoring.yml is intentionally absent.
                        withCredentials([sshUserPrivateKey(
                                credentialsId: 'ec2-ssh-key',
                                keyFileVariable: 'SSH_KEY',
                                usernameVariable: 'SSH_USER')]) {
                            sh '''
                                test -n "$EC2_HOST" || { echo "EC2_HOST not set"; exit 1; }
                                ssh -i "$SSH_KEY" -o StrictHostKeyChecking=no \
                                  "$SSH_USER@$EC2_HOST" \
                                  "cd ~/devops-semester-project && \
                                   IMAGE_TAG=$IMAGE_TAG DOCKERHUB_USERNAME=$DOCKERHUB_USERNAME \
                                   docker compose -f docker-compose.yml pull && \
                                   IMAGE_TAG=$IMAGE_TAG DOCKERHUB_USERNAME=$DOCKERHUB_USERNAME \
                                   docker compose -f docker-compose.yml up -d && \
                                   curl -sf http://localhost:4000/health"
                            '''
                        }
                    } else if (params.DEPLOY_TARGET == 'ecs') {
                        // Placeholder for the ECS path: force a new deployment
                        // of the existing service (task definition must already
                        // reference the ECR images / :latest or the new SHA).
                        withCredentials([
                            string(credentialsId: 'aws-access-key', variable: 'AWS_ACCESS_KEY_ID'),
                            string(credentialsId: 'aws-secret-key', variable: 'AWS_SECRET_ACCESS_KEY')
                        ]) {
                            sh '''
                                aws ecs update-service --region "$AWS_REGION" \
                                  --cluster devops-cluster \
                                  --service devops-service \
                                  --force-new-deployment
                            '''
                        }
                    }
                }
            }
        }
    }

    post {
        always {
            // Trivy reports + Playwright HTML report / traces / screenshots.
            archiveArtifacts artifacts: 'reports/**, tests/playwright/playwright-report/**, tests/playwright/test-results/**',
                             allowEmptyArchive: true
            // JUnit results if a test runner emitted them (backend/Playwright
            // junit reporter); empty is fine, hence allowEmptyResults.
            junit allowEmptyResults: true,
                  testResults: '**/test-results/**/*.xml, **/junit*.xml'
            sh 'docker compose -f docker-compose.yml down -v || true'
        }
        success {
            echo "Pipeline succeeded. Images: ${env.FRONTEND_IMAGE}:${env.IMAGE_TAG}, ${env.BACKEND_IMAGE}:${env.IMAGE_TAG}"
        }
        failure {
            echo 'Pipeline FAILED — check the stage log, Trivy reports (reports/), ' +
                 'SonarQube dashboard (:9000) and Playwright report artifacts. ' +
                 'Nothing was pushed/deployed if failure occurred before Push Images.'
        }
    }
}
