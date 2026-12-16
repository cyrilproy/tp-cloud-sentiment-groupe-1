# Étape 4 : observabilité (Grafana Cloud + Alloy)

Ce dossier contient tout ce qu'il faut pour superviser l'API : l'agent Alloy collecte les métriques et les envoie à Grafana Cloud, où un dashboard les affiche.

```
API (/metrics)  ─┐
                 ├─►  Alloy (namespace monitoring)  ─►  Grafana Cloud : dashboard + alerte
cAdvisor (CPU,  ─┘
mémoire des pods)
```

|Fichier|Rôle|
|-|-|
|`alloy-values.yaml`|Valeurs Helm : configuration d'Alloy (collecte de l'API et de cAdvisor, envoi vers Grafana Cloud)|
|`alloy-rbac.yaml`|Droit de lire les métriques cAdvisor (`nodes/proxy`). Sans lui : erreur 403|
|`dashboard-sentiment-kpi.json`|Dashboard Grafana : KPI techniques, machine learning et métier|

**Aucun identifiant n'est dans le dépôt**. L'URL, l'utilisateur et le jeton Grafana sont dans un Secret Kubernetes.

## Prérequis

* L'application déployée (étape 3) : `kubectl get pods -n sentiment` montre les pods `api` et `postgres` en `Running`.
* Un compte Grafana Cloud (offre gratuite, région européenne).
* Helm. Si `helm.exe` est bloqué par Windows, voir la note en bas.

## 1\. Récupérer les identifiants Grafana Cloud

Dans le portail grafana.com, sur le stack : tuile **Prometheus**, bouton **Details**. Noter :

* l'URL de remote write (elle se termine par `/api/prom/push`) ;
* l'identifiant d'instance (*Username*) ;
* un jeton avec le scope `metrics:write` (*Access Policies*), à copier tout de suite.

## 2\. Installer Alloy

```bash
kubectl create namespace monitoring

kubectl create secret generic grafana-cloud -n monitoring \\
  --from-literal=url="URL\_REMOTE\_WRITE" \\
  --from-literal=user="ID\_INSTANCE" \\
  --from-literal=token="JETON"

kubectl apply -f observability/alloy-rbac.yaml

helm repo add grafana https://grafana.github.io/helm-charts
helm repo update
helm install alloy grafana/alloy -n monitoring -f observability/alloy-values.yaml
```

Remplacer `URL\_REMOTE\_WRITE`, `ID\_INSTANCE` et `JETON` par les vraies valeurs (sans les committer).

## 3\. Vérifier

```bash
kubectl get pods -n monitoring
kubectl logs -n monitoring deploy/alloy -c alloy --tail=50
```

Le pod `alloy` doit être en `2/2 Running`. Dans Grafana Cloud, **Explore**, source se terminant par `-prom` :

* `up{job="api"}` doit montrer une série par pod de l'API (valeur 1) ;
* `container\_memory\_working\_set\_bytes{namespace="sentiment"}` doit montrer la mémoire des pods.

L'interface d'Alloy donne l'état de chaque cible :

```bash
kubectl port-forward -n monitoring deploy/alloy 12345:12345
# puis http://localhost:12345, composants prometheus.scrape.api et prometheus.scrape.cadvisor
```

## 4\. Importer le dashboard

Grafana Cloud : **Dashboards › New › Import**, charger `dashboard-sentiment-kpi.json`, choisir la source de données Prometheus (celle qui se termine par `-prom`).

Les panneaux de latence, d'erreurs et de machine learning restent vides sans trafic. Pour en générer :

```bash
kubectl port-forward service/api 8000:80 -n sentiment
# puis des prédictions sur http://localhost:8000
```

## Problèmes connus

* **403 Forbidden sur le job `cadvisor`** : appliquer `alloy-rbac.yaml`.
* **Pod Alloy en `CreateContainerConfigError`** : le Secret `grafana-cloud` n'existe pas, ou pas dans le namespace `monitoring`.
* **Aucune donnée dans Grafana alors qu'Alloy tourne** : vérifier que l'URL du Secret se termine bien par `/api/prom/push`, puis recréer le Secret et supprimer le pod Alloy.
* **Panneaux vides après un redémarrage de l'API** : actualiser le panneau et générer du trafic, les compteurs repartent de zéro.

## Note : `helm.exe` bloqué par Windows

Si une stratégie de contrôle d'application bloque `helm.exe`, Helm peut tourner dans un conteneur :

```powershell
docker run --rm -it -v "${env:USERPROFILE}\\.kube:/root/.kube" -v "${PWD}:/work" -w /work --entrypoint sh alpine/helm
```

Puis, dans ce conteneur, `helm repo add ...`, et `helm install ...` avec les options `--kube-apiserver https://host.docker.internal:PORT --kube-insecure-skip-tls-verify` (le port est celui du `server:` de `\~/.kube/config`).

