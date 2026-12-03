import React, { Suspense, useEffect } from 'react';
/* Import HashRouter and routing components from react-router-dom */
import { HashRouter, Routes, Route, Navigate } from 'react-router-dom';
import { getAppConfig, fetchAppConfigFromDB } from './lib/appConfig';

/* Import all page components */
const Login = lazyPage(() => import('./pages/Login'), 'Login');
const ResetPassword = lazyPage(() => import('./pages/ResetPassword'), 'ResetPassword');
const Dashboard = lazyPage(() => import('./pages/Dashboard'), 'Dashboard');
const FarmersList = lazyPage(() => import('./pages/farmers/FarmersList'), 'FarmersList');
const FarmerDetail = lazyPage(() => import('./pages/farmers/FarmerDetail'), 'FarmerDetail');
const FarmerForm = lazyPage(() => import('./pages/farmers/FarmerForm'), 'FarmerForm');
const PurchasesList = lazyPage(() => import('./pages/purchases/PurchasesList'), 'PurchasesList');
const NewPurchase = lazyPage(() => import('./pages/purchases/NewPurchase'), 'NewPurchase');
const PurchaseDetail = lazyPage(() => import('./pages/purchases/PurchaseDetail'), 'PurchaseDetail');
const SupplierPurchaseForm = lazyPage(() => import('./pages/purchases/SupplierPurchaseForm'), 'SupplierPurchaseForm');
const ProductsList = lazyPage(() => import('./pages/products/ProductsList'), 'ProductsList');
const ProductForm = lazyPage(() => import('./pages/products/ProductForm'), 'ProductForm');
const SheltersList = lazyPage(() => import('./pages/shelters/SheltersList'), 'SheltersList');
const ShelterForm = lazyPage(() => import('./pages/shelters/ShelterForm'), 'ShelterForm');
const GroupsList = lazyPage(() => import('./pages/groups/GroupsList'), 'GroupsList');
const GroupForm = lazyPage(() => import('./pages/groups/GroupForm'), 'GroupForm');
const InventoryList = lazyPage(() => import('./pages/inventory/InventoryList'), 'InventoryList');
const StockAdjustment = lazyPage(() => import('./pages/inventory/StockAdjustment'), 'StockAdjustment');
const FixedAssetsList = lazyPage(() => import('./pages/inventory/FixedAssetsList'), 'FixedAssetsList');
const CoaList = lazyPage(() => import('./pages/accounting/CoaList'), 'CoaList');
const JournalsList = lazyPage(() => import('./pages/accounting/JournalsList'), 'JournalsList');
const NewJournal = lazyPage(() => import('./pages/accounting/NewJournal'), 'NewJournal');
const JournalDetail = lazyPage(() => import('./pages/accounting/JournalDetail'), 'JournalDetail');
const EditJournal = lazyPage(() => import('./pages/accounting/EditJournal'), 'EditJournal');
const GeneralLedger = lazyPage(() => import('./pages/accounting/GeneralLedger'), 'GeneralLedger');
const IncomeStatement = lazyPage(() => import('./pages/accounting/IncomeStatement'), 'IncomeStatement');
const BalanceSheet = lazyPage(() => import('./pages/accounting/BalanceSheet'), 'BalanceSheet');
const CashFlow = lazyPage(() => import('./pages/accounting/CashFlow'), 'CashFlow');
const SalesList = lazyPage(() => import('./pages/sales/SalesList'), 'SalesList');
const NewSale = lazyPage(() => import('./pages/sales/NewSale'), 'NewSale');
const BatchList = lazyPage(() => import('./pages/production/BatchList'), 'BatchList');
const CreateBatch = lazyPage(() => import('./pages/production/CreateBatch'), 'CreateBatch');
const BatchDetail = lazyPage(() => import('./pages/production/BatchDetail'), 'BatchDetail');
const LotList = lazyPage(() => import('./pages/production/LotList'), 'LotList');
const CreateLot = lazyPage(() => import('./pages/production/CreateLot'), 'CreateLot');
const LotDetail = lazyPage(() => import('./pages/production/LotDetail'), 'LotDetail');
const PublicTraceability = lazyPage(() => import('./pages/public/PublicTraceability'), 'PublicTraceability');
const CommoditySalesList = lazyPage(() => import('./pages/sales/CommoditySalesList'), 'CommoditySalesList');
const NewCommoditySale = lazyPage(() => import('./pages/sales/NewCommoditySale'), 'NewCommoditySale');
const CommoditySaleDetail = lazyPage(() => import('./pages/sales/CommoditySaleDetail'), 'CommoditySaleDetail');
const FarmerMap = lazyPage(() => import('./pages/map/FarmerMap'), 'FarmerMap');
const UserManagement = lazyPage(() => import('./pages/staff/UserManagement'), 'UserManagement');
const StaffList = lazyPage(() => import('./pages/staff/StaffList'), 'StaffList');
const StaffForm = lazyPage(() => import('./pages/staff/StaffForm'), 'StaffForm');
const SavingsList = lazyPage(() => import('./pages/finance/SavingsList'), 'SavingsList');
const LoansList = lazyPage(() => import('./pages/finance/LoansList'), 'LoansList');
const OperationalList = lazyPage(() => import('./pages/finance/OperationalList'), 'OperationalList');
const ExpenseForm = lazyPage(() => import('./pages/finance/ExpenseForm'), 'ExpenseForm');
const VendorList = lazyPage(() => import('./pages/finance/VendorList'), 'VendorList');
const Overview = lazyPage(() => import('./pages/Overview'), 'Overview');
const DatabaseDocs = lazyPage(() => import('./pages/DatabaseDocs'), 'DatabaseDocs');
const RolesDocs = lazyPage(() => import('./pages/RolesDocs'), 'RolesDocs');
const ApiDocs = lazyPage(() => import('./pages/ApiDocs'), 'ApiDocs');
const DeploymentDocs = lazyPage(() => import('./pages/DeploymentDocs'), 'DeploymentDocs');
const NextJsReadme = lazyPage(() => import('./pages/NextJsReadme'), 'NextJsReadme');
const Settings = lazyPage(() => import('./pages/Settings'), 'Settings');
const RegionalData = lazyPage(() => import('./pages/master/RegionalData'), 'RegionalData');
const MobileIntegrationDocs = lazyPage(() => import('./pages/docs/MobileIntegrationDocs'), 'MobileIntegrationDocs');
import { AuthProvider } from './contexts/AuthContext';
import { ProtectedRoute } from './components/auth/ProtectedRoute';
import { ErrorBoundary, RouteLoader } from './components/AppFallback';
import { lazyPage } from './lib/lazyPage';

const App = () => {
  useEffect(() => {
    fetchAppConfigFromDB();
  }, []);

  return (
    <ErrorBoundary>
      <AuthProvider>
      {/* HashRouter menjaga kompatibilitas dengan static hosting dan subdomain. */}
      <HashRouter>
        <Suspense fallback={<RouteLoader />}>
        <Routes>
          {/* Route publik */}
          <Route path="/" element={<Login />} />
          <Route path="/reset-password" element={<ResetPassword />} />
          <Route path="/trace/:lotCode" element={<PublicTraceability />} />
          <Route path="/settings" element={<Settings />} />

          {/* Seluruh modul ERP wajib memiliki sesi staff atau mode demo eksplisit. */}
          <Route element={<ProtectedRoute />}>
        <Route path="/dashboard" element={<Dashboard />} />

        {/* Farmers & Land Management */}
        <Route path="/farmers" element={<FarmersList />} />
        <Route path="/farmers/new" element={<FarmerForm />} />
        <Route path="/farmers/:id" element={<FarmerDetail />} />
        <Route path="/farmers/edit/:id" element={<FarmerForm />} />
        <Route path="/map/farmers" element={<FarmerMap />} />

        {/* Master Data Routes */}
        <Route path="/groups" element={<GroupsList />} />
        <Route path="/groups/new" element={<GroupForm />} />
        <Route path="/groups/edit/:id" element={<GroupForm />} />
        <Route path="/products" element={<ProductsList />} />
        <Route path="/products/new" element={<ProductForm />} />
        <Route path="/shelters" element={<SheltersList />} />
        <Route path="/shelters/new" element={<ShelterForm />} />
        <Route path="/master/regional" element={<RegionalData />} />

        {/* Procurement & Stock Operations */}
        <Route path="/purchases" element={<PurchasesList />} />
        <Route path="/purchases/new" element={<NewPurchase />} />
        <Route path="/purchases/supplier" element={<SupplierPurchaseForm />} />
        <Route path="/purchases/supplier/edit/:id" element={<SupplierPurchaseForm />} />
        <Route path="/purchases/:id" element={<PurchaseDetail />} />
        <Route path="/inventory" element={<InventoryList />} />
        <Route path="/inventory/adjustment" element={<StockAdjustment />} />
        <Route path="/inventory/fixed-assets" element={<FixedAssetsList />} />

        {/* Retail Module */}
        <Route path="/sales/retail" element={<SalesList />} />
        <Route path="/sales/new" element={<NewSale />} />

        {/* Production & B2B Supply Chain */}
        <Route path="/production" element={<BatchList />} />
        <Route path="/production/new" element={<CreateBatch />} />
        <Route path="/production/:id" element={<BatchDetail />} />
        <Route path="/production/lots" element={<LotList />} />
        <Route path="/production/lots/:id" element={<LotDetail />} />
        <Route path="/sales/lot/new" element={<CreateLot />} />
        <Route path="/sales/commodity" element={<CommoditySalesList />} />
        <Route path="/sales/commodity/new" element={<NewCommoditySale />} />
        <Route path="/sales/commodity/:id" element={<CommoditySaleDetail />} />

        {/* Finance & Accounting Module */}
        <Route path="/finance/savings" element={<SavingsList />} />
        <Route path="/finance/loans" element={<LoansList />} />
        <Route path="/finance/operational" element={<OperationalList />} />
        <Route path="/finance/expenses/new" element={<ExpenseForm />} />
        <Route path="/finance/expenses/edit/:id" element={<ExpenseForm />} />
        <Route path="/finance/vendors" element={<VendorList />} />
        <Route path="/accounting/coa" element={<CoaList />} />
        <Route path="/accounting/journals" element={<JournalsList />} />
        <Route path="/accounting/journals/new" element={<NewJournal />} />
        <Route path="/accounting/journals/:id" element={<JournalDetail />} />
        <Route path="/accounting/journals/edit/:id" element={<EditJournal />} />
        <Route path="/accounting/ledger" element={<GeneralLedger />} />
        <Route path="/accounting/income-statement" element={<IncomeStatement />} />
        <Route path="/accounting/balance-sheet" element={<BalanceSheet />} />
        <Route path="/accounting/cash-flow" element={<CashFlow />} />

        {/* HR & Access Control */}
        <Route path="/staff" element={<StaffList />} />
        <Route path="/staff/new" element={<StaffForm />} />
        {/* Manajemen akun & role hanya untuk admin (lihat panduan bootstrap di README). */}
        <Route element={<ProtectedRoute allowedRoles={['super_admin', 'admin']} />}>
          <Route path="/staff/users" element={<UserManagement />} />
        </Route>

        {/* System & Documentation Routes */}
        <Route path="/docs/overview" element={<Overview />} />
        <Route path="/docs/database" element={<DatabaseDocs />} />
        <Route path="/docs/roles" element={<RolesDocs />} />
        <Route path="/docs/api" element={<ApiDocs />} />
        <Route path="/docs/deploy" element={<DeploymentDocs />} />
        <Route path="/docs/nextjs" element={<NextJsReadme />} />
        <Route path="/docs/mobile-logic" element={<MobileIntegrationDocs />} />
          </Route>

        {/* Default fallback route */}
        <Route path="*" element={<Navigate to="/dashboard" replace />} />
        </Routes>
        </Suspense>
      </HashRouter>
      </AuthProvider>
    </ErrorBoundary>
  );
};

/* Fixing error: Module '"file:///App"' has no default export */
export default App;
