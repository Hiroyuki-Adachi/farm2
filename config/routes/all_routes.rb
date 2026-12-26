namespace :sorimachi do
  resources :imports, only: [:index, :create] do
    collection do
      post :auto_allocate
      post :update_allocation
      post :update_detail
      post :reallocate_row
    end
  end
  resources :accounts, param: "code", except: [:show, :new]
  resources :totals, only: [:index]
  resources :work_types, param: "sorimachi_journal_id", only: [:edit, :update]
end
namespace :plans do
  scope '/:mode' do
    resources :lands, only: [:index, :new, :create, :destroy]
  end
  resources :work_types, only: [:new, :create] do
    collection do
      post :import
    end
  end
end
namespace :gaps do
  resources :land_term_marks, only: [:index, :create, :update, :destroy] do
    collection do
      get :autocomplete
    end
  end
  resources :monthly_reports, only: [:index] do
    member do
      get :months
    end
  end
  resources :harvests, only: [:index] do
    member do
      get :months
    end
  end
  resources :chemicals, only: [:index]
  resources :health, only: [:index]
  resources :maintenances, only: [:index]
  resources :cleanings, only: [:index, :edit, :update]
  resources :trainings, only: [:index, :show, :edit, :update, :destroy]
  resources :accidents do
    member do
      get 'works/:worked_at', to: 'accidents#works', as: 'works'
      get 'audiences/:work_id', to: 'accidents#audiences', as: 'audiences'
    end
  end
end
namespace :tablets do
  root "sessions#new"
  resource :session, only: [:new]
  resource :id_login, only: [:create, :edit, :update]
  resources :qr_login, param: :token, only: [:create] do
    member do
      get :qrcode
      post :consume
    end
  end
  resources :menu, only: [:index]
  namespace :plans do
    resources :work_types, only: [:new, :create]
    resources :lands, only: [:new, :create] do
      delete :clear, on: :collection
    end
  end
  resources :maps, only: [:index]
  resources :harvest_whole_crops, only: [] do
    get :map, on: :collection
  end
  resources :harvest_rices, only: [] do
    get :map, on: :collection
  end
  namespace :lands do
    resources :chemicals, only: [:index]
  end
  resources :statistics, only: [:index] do
    collection do
      get :tab1
      get :tab2
      get :tab3
      get :tab4
      get :tab5
      get :tab6
    end
  end
end
resources :ip_lists, only: [:new, :create, :edit, :update]
resources :zgis, only: [:new, :create]
resources :work_seedlings, only: [:index]
resources :owned_rices, only: [:index, :edit, :update]
resources :owned_rice_prices, only: [:index, :create, :edit, :update, :destroy]
resources :harvest_whole_crops, only: [:index] do
  collection do
    get :map
  end
end
resources :harvest_rices, only: [:index] do
  get :map, on: :collection
end
resources :dryings, except: [:new] do
  member do
    post :copy
  end
end
resources :calendar_work_kinds, only: [:index, :create]
resources :calendars, only: [:index]
namespace :calendars do
  resources :excels, param: :months, only: [:index]
end
resources :contracts, only: [:index]
resources :minutes, only: [:index, :create, :show, :destroy]
resources :whole_crops, only: [:index]
resources :total_seedlings, only: [:index]
resources :total_chemicals, only: [:index]
resources :total_dryings, only: [:index]
resources :total_owned_rices, only: [:index]
resources :seedling_results, param: "seedling_home_id", only: [:index, :edit, :update] do
  collection do
    get :work_results
  end
end
resources :seedling_costs, param: "seedling_id", only: [:index, :create, :edit, :update]
resources :chemical_costs, except: [:destroy]
resources :fuel_costs, only: [:index, :create]
resources :machine_reserve_fund_details, only: [:index, :new, :create, :destroy]
resources :machine_reserve_fund_costs, only: [:index, :edit, :update] do
  post :reallocate, on: :member
end
resources :machine_reserve_funds, except: [:show] do
  collection do
    get :machines
  end
end
resources :total_costs, only: [:index, :create, :destroy]
namespace :total_costs do
  resources :machines, only: [:index]
end
resources :land_places, except: [:show]
resources :cost_types, except: [:show]
resources :organizations, param: nil, only: [:edit, :update] do
  member do
    post :issue_printer_token
    delete :revoke_printer_token
  end
end
resources :systems, param: nil, only: [:edit, :update]
resources :land_costs, param: "land_id", only: [:index, :create, :edit, :update] do
  collection do
    get :map
    get :work_types
  end
end

resources :schedules, except: [:show] do
  collection do
    get :work_types
  end
  resources :workers, controller: "schedules/workers", only: [:new, :create]
end
resources :broccoli, param: "work_id", only: [:edit, :update, :destroy]
resources :sessions, only: [:new, :create, :index]
namespace :sessions do
  resources :qr_login, param: :token, only: [:create] do
    member do
      get :qrcode
      post :consume
    end
  end
end
resources :sessions, only: [:show], param: :token
resources :banks, only: [] do
  collection do
    get :lookup
  end
end
resources :machine_types, except: [:show]
resources :chemical_types, except: [:show]
resources :work_kinds, except: [:show]
resources :work_types, except: [:show] do
  get :icon, to: "work_types#icon", as: :icon, on: :member
end
namespace :lands do
  resources :cards, param: "land_id", only: [:index, :show]
  resources :groups, except: [:show] do
    collection do
      get :autocomplete
    end
  end
  resources :fees, only: [:index, :create, :edit, :update]
  resources :totals, only: [:index]
  resources :straws, only: [:index]
  resources :chemicals, only: [:index]
end
resources :lands, except: [:show] do
  resources :owners, controller: "lands/owners", only: [:index, :create, :destroy]
  resources :managers, controller: "lands/managers", only: [:index, :create, :destroy]
end
resources :homes, except: [:show]
resources :institutions, except: [:show]
resources :workers, except: [:show]
namespace :machines do
  resources :trucks, only: [:index, :create]
end
resources :machines, except: [:show]
resources :chemicals, except: [:show] do
  resources :stocks, controller: "chemicals/stocks", except: [:show, :index] do
    collection do
      get :search
    end
  end
end
namespace :chemicals do
  resources :inventories, except: [:show]
  resources :stores, except: [:show]
  resources :stocks, only: [:index] do
    collection do
      get :load
    end
  end
  resources :annuals, only: [:create]
end
resources :sections, except: [:show]
resources :print_templates, except: [:show] do
  member do
    get :pdf
  end
end
resources :print_jobs, only: [:index] do
  member do
    patch :cancel
  end
end
# 印刷エージェント(ラズパイ)用API(#1364)
namespace :api do
  namespace :printer do
    resources :jobs, only: [] do
      collection do
        post :claim
      end
      member do
        get :pdf
        post :result
      end
    end
  end
end
namespace :statistics do
  resources :work_days, only: [:index]
  resources :workers, only: [:index]
  resources :areas, only: [:index]
  resources :machines, only: [:index]
end
resources :statistics, only: [:index] do
  collection do
    get :tab1
    get :tab2
    get :tab3
    get :tab4
  end
end
resources :fixes, param: "fixed_at", except: [:edit, :update] do
  resource :zengin_payment, only: [:show, :create, :edit, :update] do
    get :detail
    get :amount_change
    patch :amount_change, action: :update_amount
    patch :restore_amount
    get :payee_change
    patch :payee_change, action: :update_payee
    get :land_fee_template
    post :land_fee_import
    post :seedling_fee_import
    post :drying_adjustment_fee_import
    get :results
    post :export
  end
end
resources :personal_informations, param: "token", only: [:show] do
  get "manifest(.:format)", to: "personal_informations#manifest", on: :member, as: :manifest,
                            defaults: { format: :json }
  resources :works, controller: "personal_informations/works", only: [:show]
  resources :lands, controller: "personal_informations/lands", only: [:index, :show]
  resources :machines, controller: "personal_informations/machines", only: [:index]
  resources :schedules, controller: "personal_informations/schedules", only: [:index]
  resource :push_subscription, controller: "personal_informations/push_subscriptions", only: [:create, :destroy] do
    patch :permission
  end
  get "schedules/workers", to: "personal_informations/schedules/workers#index", as: :schedules_workers
  get "schedules/workers/edit", to: "personal_informations/schedules/workers#edit", as: :schedules_workers_edit
  patch "schedules/workers/edit", to: "personal_informations/schedules/workers#update"
  resources :statistics, controller: "personal_informations/statistics", only: [:index]
  resources :seedlings, controller: "personal_informations/seedlings", only: [:index]
  resources :contracts, controller: "personal_informations/contracts", only: [:index]
  resources :dryings, controller: "personal_informations/dryings", only: [:index]
  resources :owned_rices, controller: "personal_informations/owned_rices", only: [:index]
  resources :minutes, controller: "personal_informations/minutes", only: [:show]
  get "topics/words/edit", to: "personal_informations/topics/words#edit", as: :edit_topics_words
  patch "topics/words", to: "personal_informations/topics/words#update", as: :topics_words
  put "topics/words", to: "personal_informations/topics/words#update"
  resources :topics, controller: "personal_informations/topics", only: [:index, :update]
  resources :maps, controller: "personal_informations/maps", only: [:index]
  resources :mail_addresses, controller: "personal_informations/mail_addresses", only: [:new, :create]
  resources :mail_confirmations, controller: "personal_informations/mail_confirmations", param: "mail_token",
                                 only: [:edit]
  resources :scans, controller: "personal_informations/scans", only: [:new, :create]
  resources :tasks, controller: "personal_informations/tasks", only: [:show]
  resources :print_jobs, controller: "personal_informations/print_jobs", only: [:new, :create, :show] do
    get :confirm, on: :collection
  end
end
resources :personal_calendars, param: "token", only: [:show]
namespace :users do
  resources :qr, only: [:index]
  resources :words, only: [:new, :create, :destroy]
  resources :mails, only: [:new, :create]
  resources :line_hooks, only: [:create]
  resources :themes, only: [:new, :create]
  resource :mfa, controller: :mfa, only: [:edit, :update, :destroy]
end
resources :users, except: [:show] do
  resources :permissions, controller: "users/permissions", only: [:new, :create]
end
resources :work_verifications, param: "work_id", only: [:index, :update, :destroy, :show]

resources :menu, only: [:index, :update] do
  member do
    get :edit_term
  end
end

resources :machine_price_headers, controller: :machine_prices, path: "machine_prices", except: [:show] do
  collection do
    get :show_machine
    get :show_type
  end
end

namespace :works do
  resources :supporters, only: [:index]
  resources :trucks, only: [:index, :create]
end

resources :works do
  resources :print, controller: "works/print", only: [:create, :destroy]
  resources :healths, controller: "works/healths", only: [:new, :create]
  resources :workers, controller: "works/workers", only: [:new, :create]
  resources :lands, controller: "works/lands", only: [:new, :create] do
    get :autocomplete, on: :collection
  end
  resources :machines, controller: "works/machines", only: [:new, :create]
  resources :remarks, controller: "works/remarks", only: [:new, :create]
  resources :chemicals, controller: "works/chemicals", only: [:new, :create], as: :use_chemicals
  resources :whole_crops, controller: "works/whole_crops", only: [:new, :create]
  collection do
    get :work_types
    get :work_kinds
  end
  member do
    get :map
  end
  resources :tasks, controller: "works/tasks", only: [:new, :create]
end

namespace :work do
  resources :categories, controller: "/works/categories", only: [:index, :new, :create, :edit, :update, :destroy]
  resources :genres, controller: "/works/genres", only: [:index, :new, :create, :edit, :update, :destroy]
end

namespace :tasks do
  resource :kanbans, only: [:show, :update]
  resource :gantts, only: [:show, :update]
end
resources :tasks, except: [:edit, :update] do
  resource :assignee, controller: "tasks/assignees", only: [:edit, :update]
  resource :description, controller: "tasks/descriptions", only: [:edit, :update]
  resource :due_on, controller: "tasks/due_dates", only: [:edit, :update]
  resource :office_role, controller: "tasks/office_roles", only: [:edit, :update]
  resource :priority, controller: "tasks/priorities", only: [:edit, :update]
  resources :status, controller: "tasks/statuses", only: [:edit, :update], param: "code"
  resource :title, controller: "tasks/titles", only: [:edit, :update]
  resource :end_reason, controller: "tasks/end_reasons", only: [:edit, :update]
  resources :watchers, controller: "tasks/watchers", only: [:create, :destroy]
  resources :comments, controller: "tasks/comments", only: [:create]
  resources :works, controller: "tasks/works", only: [:index, :update, :destroy]
  resources :events, only: [] do
    resource :comment, controller: "tasks/event_comments", only: [:show, :edit, :create, :update]
  end
end
resources :task_templates, controller: "tasks/templates", except: [:show]
resources :work_results, only: [:index]
resources :machine_results, only: [:index]
resources :work_chemicals, only: [:index]
resources :health, only: [:index]

root controller: :sessions, action: :new
