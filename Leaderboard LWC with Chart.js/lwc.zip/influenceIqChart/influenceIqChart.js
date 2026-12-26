import { LightningElement, api } from 'lwc';
import { loadScript } from 'lightning/platformResourceLoader';
import CHART_JS from '@salesforce/resourceUrl/ChartJS';

const CHART_SCRIPT_PATH = `${CHART_JS}/chart.umd.min.js`;
const DEFAULT_HEIGHT_PX = 260;

/**
 * Safely clones objects/arrays passed from LWC @api/@wire proxies while
 * preserving callback functions (e.g., Chart.js tooltip or tick formatters).
 */
function cloneConfig(value) {
    if (value === null || typeof value !== 'object') {
        return value;
    }
    if (Array.isArray(value)) {
        return value.map((item) => cloneConfig(item));
    }
    const copy = {};
    Object.keys(value).forEach((key) => {
        copy[key] = cloneConfig(value[key]);
    });
    return copy;
}

export default class InfluenceIqChart extends LightningElement {
    @api emptyMessage = 'No data available to display.';
    @api ariaLabel = 'InfluenceIQ data visualization';

    _chartType = 'bar';
    _chartData = null;
    _chartOptions = null;
    _height = DEFAULT_HEIGHT_PX;

    chartInstance = null;
    isLibraryLoaded = false;
    isLoading = false;
    hasAttemptedLoad = false;
    errorMessage = '';

    @api
    get chartType() {
        return this._chartType;
    }
    set chartType(value) {
        this._chartType = value || 'bar';
        this.scheduleRender();
    }

    @api
    get chartData() {
        return this._chartData;
    }
    set chartData(value) {
        this._chartData = value;
        this.scheduleRender();
    }

    @api
    get chartOptions() {
        return this._chartOptions;
    }
    set chartOptions(value) {
        this._chartOptions = value;
        this.scheduleRender();
    }

    @api
    get height() {
        return this._height;
    }
    set height(value) {
        const parsed = parseInt(value, 10);
        this._height = Number.isFinite(parsed) && parsed > 0 ? parsed : DEFAULT_HEIGHT_PX;
    }

    get containerStyle() {
        return `height: ${this._height}px;`;
    }

    get hasData() {
        if (!this._chartData) {
            return false;
        }
        const labels = this._chartData.labels;
        const datasets = this._chartData.datasets;
        return (
            Array.isArray(labels) &&
            labels.length > 0 &&
            Array.isArray(datasets) &&
            datasets.length > 0
        );
    }

    get showEmptyState() {
        return !this.isLoading && !this.errorMessage && !this.hasData;
    }

    get canvasContainerClass() {
        const hide = this.isLoading || Boolean(this.errorMessage) || !this.hasData;
        return hide ? 'chart-container is-hidden' : 'chart-container';
    }

    renderedCallback() {
        if (!this.isLibraryLoaded && !this.hasAttemptedLoad) {
            this.loadChartLibrary();
        } else if (this.isLibraryLoaded && this.hasData && !this.chartInstance) {
            this.renderChart();
        }
    }

    disconnectedCallback() {
        this.destroyChart();
    }

    loadChartLibrary() {
        this.hasAttemptedLoad = true;
        this.isLoading = true;
        this.errorMessage = '';

        loadScript(this, CHART_SCRIPT_PATH)
            .then(() => {
                if (typeof window.Chart === 'undefined') {
                    throw new Error('Chart.js loaded, but window.Chart is unavailable.');
                }
                this.isLibraryLoaded = true;
                this.isLoading = false;
                this.scheduleRender();
            })
            .catch((error) => {
                this.isLoading = false;
                this.errorMessage = this.formatError(
                    error,
                    'Unable to load the Chart.js static resource. Confirm ChartJS is deployed.'
                );
            });
    }

    scheduleRender() {
        if (!this.isLibraryLoaded || this.isLoading) {
            return;
        }
        // Wait for the next microtask so template visibility flags finish updating
        Promise.resolve().then(() => {
            if (!this.isConnected) {
                return;
            }
            if (!this.hasData) {
                this.destroyChart();
                return;
            }
            this.renderChart();
        });
    }

    renderChart() {
        const container = this.template.querySelector('[data-id="chart-container"]');
        if (!container || typeof window.Chart === 'undefined' || !this.hasData) {
            return;
        }

        // Always destroy the previous chart instance before recreating to avoid memory leaks
        this.destroyChart();
        container.innerHTML = '';

        const canvas = document.createElement('canvas');
        canvas.setAttribute('aria-label', this.ariaLabel);
        canvas.setAttribute('role', 'img');
        container.appendChild(canvas);

        try {
            const safeData = cloneConfig(this._chartData);
            const userOptions = this._chartOptions ? cloneConfig(this._chartOptions) : {};
            const mergedOptions = {
                responsive: true,
                maintainAspectRatio: false,
                ...userOptions
            };

            const ctx = canvas.getContext('2d');
            this.chartInstance = new window.Chart(ctx, {
                type: this._chartType,
                data: safeData,
                options: mergedOptions
            });
            this.errorMessage = '';
        } catch (error) {
            this.errorMessage = this.formatError(error, 'Failed to render chart visualization.');
        }
    }

    destroyChart() {
        if (this.chartInstance) {
            try {
                this.chartInstance.destroy();
            } catch (ignored) {
                // Ignore destroy errors during teardown
            }
            this.chartInstance = null;
        }
    }

    formatError(error, fallback) {
        if (!error) {
            return fallback;
        }
        if (typeof error === 'string') {
            return error;
        }
        if (error.body && error.body.message) {
            return error.body.message;
        }
        if (error.message) {
            return error.message;
        }
        return fallback;
    }
}
