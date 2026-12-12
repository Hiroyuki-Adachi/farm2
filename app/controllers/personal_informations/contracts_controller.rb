class PersonalInformations::ContractsController < PersonalInformationsController
  def index
    @works = WorkDecorator.decorate_collection(
      Work.for_contract(@worker, personal_work_period.display_from, current_organization.contract_work_type_id)
    )
  end
end
