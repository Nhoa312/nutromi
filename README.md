<p align="center">
  <img src="assets/logo_nutromi.png" alt="Nutromi" width="200">
</p>

# Nutromi

**¿Qué cocino con lo que ya tengo?** Nutromi te ayuda a responder esa pregunta con recetas que se ajustan a los ingredientes de tu nevera, tu tiempo y tu presupuesto. Está pensada para estudiantes que quieren organizar sus comidas y aprovechar mejor lo que compran.

[⬇️ Descargar el APK para Android](https://github.com/Nhoa312/nutromi/releases)

## ¿Qué puedes hacer?

- **My Fridge** · Registra ingredientes con sugerencias mientras escribes. Marca los que quieres usar pronto con **Use soon**.
- **Recipes** · Encuentra recetas según tus ingredientes, preferencias, tiempo y presupuesto. Nutromi da prioridad a las recetas que aprovechan los productos marcados **Use soon**.
- **Favoritas** · Guarda las recetas que te gustan para volver a encontrarlas. Tus favoritas también ayudan a personalizar futuras recomendaciones.
- **Calorie Calculator** · Registra las calorías del desayuno, almuerzo y cena, y consulta tu progreso frente a la meta diaria de tu perfil.

## Instalar en Android

1. Abre [Releases](https://github.com/Nhoa312/nutromi/releases) desde tu teléfono.
2. En la versión más reciente, abre **Assets** y descarga `app-release.apk`.
3. Abre el archivo desde **Descargas** y sigue las indicaciones de Android.

La búsqueda de recetas requiere conexión a Internet. Tu perfil, nevera, favoritas y registro de calorías se guardan en el dispositivo.

## API de recomendaciones

Las recetas las elige un modelo de recomendación que corre en un servidor, en esta dirección:

**https://nutromi-api.onrender.com**

- Para probarla desde el navegador, abre [/docs](https://nutromi-api.onrender.com/docs). Ahí se puede enviar una despensa de ejemplo y ver qué recetas recomienda.
- Para comprobar que está funcionando, abre [/health](https://nutromi-api.onrender.com/health).
- El servidor es gratuito y se duerme tras 15 minutos sin uso. La primera consulta después de eso puede tardar alrededor de un minuto; las siguientes tardan menos de un segundo.

El código del modelo y de la API está en el repositorio [danielafercis9/nutromi](https://github.com/danielafercis9/nutromi).

## Cuaderno del modelo

[`modelo/entrenamiento_ranker.ipynb`](modelo/entrenamiento_ranker.ipynb) explica paso a paso cómo se entrenó y evaluó el modelo: los datos, las características, el entrenamiento con XGBoost (*learning to rank*), la comparación con el baseline de reglas y las conclusiones, con tablas y gráficos.

**Para leerlo** no hace falta instalar nada: ábrelo aquí en GitHub. Ya incluye todos los resultados y gráficos.

**Para ejecutarlo** se necesita el código del modelo:

1. Clona [danielafercis9/nutromi](https://github.com/danielafercis9/nutromi) y, dentro de esa carpeta, instala las dependencias:
   ```powershell
   python -m venv .venv
   .venv\Scripts\python -m pip install -r requirements.txt
   ```
2. Descarga el dataset de Kaggle "Food.com Recipes and Reviews" y deja `recipes.csv` y `reviews.parquet` en `data/raw/`.
3. Genera los datos (tarda unos 15 minutos en total):
   ```powershell
   .venv\Scripts\python scripts/01_audit_recipes.py
   .venv\Scripts\python scripts/02_build_catalog.py
   .venv\Scripts\python scripts/04_build_ltr_dataset.py
   ```
4. Copia `entrenamiento_ranker.ipynb` a la carpeta `notebooks/` de ese repositorio, ábrelo en VS Code o Jupyter con el entorno `.venv` y ejecuta todas las celdas. El entrenamiento tarda unos 4 minutos; con `REENTRENAR = False` se carga el modelo ya entrenado.
