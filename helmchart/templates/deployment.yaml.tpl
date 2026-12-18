apiVersion: apps/v1
kind: Deployment
metadata:
  name: {{ include "agentchart.deploymentname" . }}
  namespace: {{ include "agentchart.namespace" . }}
  labels:
    {{- include "agentchart.labels" . | nindent 4 }}

spec:
  replicas: 1

  selector:
    matchLabels:
      app: {{ include "agentchart.podname" . }}

  template:
    metadata:
      labels:
        app: {{ include "agentchart.podname" . }}

    spec:
      serviceAccountName: {{ include "agentchart.serviceaccountname" . }}

      containers:
        - name: {{ include "agentchart.podname" . }}
          image: "{{ .Values.image.repository }}:{{ .Values.image.tag }}"
          imagePullPolicy: {{ .Values.image.pullPolicy }}

          command: ["/bin/sh", "-c"]

          args:
            - |
              update-ca-certificates
              exec ./device-agent -config /config/config.yaml

          env:
            - name: KUBERNETES_SERVICE_HOST
              value: "kubernetes.default.svc"

            - name: KUBERNETES_SERVICE_PORT
              value: "443"

          volumeMounts:
            # ConfigMap + device-agent Secret are combined here.
            - name: agent-config-volume
              mountPath: /config
              readOnly: true

            # Workload target profile directory mounted from host for live updates.
            - name: profile-volume
              mountPath: /profile
              readOnly: true

            # Persistent application data.
            - name: data-volume
              mountPath: /data

            # Harbor CA certificate.
            - name: certs
              mountPath: /certs
              readOnly: true

            - name: certs
              mountPath: /usr/local/share/ca-certificates/harbor.crt
              subPath: harbor.crt
              readOnly: true

      volumes: 

        # Combine the non-sensitive ConfigMap files with the
        # sensitive device-agent configuration Secret.
        - name: agent-config-volume
          projected:
            sources:

              # config.yaml and profiles.json
              - configMap:
                  name: {{ include "agentchart.configmapname" . }}

              # Identity and MIS (items come from values.yaml, overridable per install)
              - secret:
                  name: {{ .Values.secrets.existingSecret }}
                  items:
                    {{- toYaml .Values.secrets.items | nindent 20 }}

        # Persistent storage.
        - name: data-volume
{{- if .Values.persistence.enabled }}
          persistentVolumeClaim:
            claimName: {{ .Values.persistence.existingClaim | default (include "agentchart.pvcname" .) }}
{{- else }}
          emptyDir: {}
{{- end }}

        # Harbor certificate Secret.
        - name: certs
          secret:
            secretName: {{ include "agentchart.certsecretname" . }}

        # Workload target profile host directory.
        - name: profile-volume
          hostPath:
            path: {{ required "profile.hostPath is required" .Values.profile.hostPath }}
            type: DirectoryOrCreate