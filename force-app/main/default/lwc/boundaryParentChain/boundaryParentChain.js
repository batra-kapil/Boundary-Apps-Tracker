import { LightningElement, api, wire } from "lwc";
import {
  getRecord,
  getFieldValue,
  getFieldDisplayValue
} from "lightning/uiRecordApi";

import OM_APP_ID from "@salesforce/schema/Object_Mapping__c.Boundary_Application__c";
import OM_APP_NAME from "@salesforce/schema/Object_Mapping__c.Boundary_Application__r.Name";
import OM_APP_CRITICALITY from "@salesforce/schema/Object_Mapping__c.Boundary_Application__r.Criticality__c";
import OM_APP_STATUS from "@salesforce/schema/Object_Mapping__c.Boundary_Application__r.Status__c";
import OM_APP_TYPE from "@salesforce/schema/Object_Mapping__c.Boundary_Application__r.Application_Type__c";
import OM_APP_TECH_OWNER from "@salesforce/schema/Object_Mapping__c.Boundary_Application__r.Technical_Owner__r.Name";
import OM_APP_BUSINESS_OWNER from "@salesforce/schema/Object_Mapping__c.Boundary_Application__r.Business_Owner__r.Name";

import FM_OM_ID from "@salesforce/schema/Field_Mapping__c.Object_Mapping__c";
import FM_OM_NAME from "@salesforce/schema/Field_Mapping__c.Object_Mapping__r.Name";
import FM_OM_OBJECT from "@salesforce/schema/Field_Mapping__c.Object_Mapping__r.Object_API_Name__c";
import FM_OM_OPERATION from "@salesforce/schema/Field_Mapping__c.Object_Mapping__r.Operation__c";
import FM_OM_SYNC from "@salesforce/schema/Field_Mapping__c.Object_Mapping__r.Sync_Frequency__c";
import FM_APP_ID from "@salesforce/schema/Field_Mapping__c.Object_Mapping__r.Boundary_Application__c";
import FM_APP_NAME from "@salesforce/schema/Field_Mapping__c.Object_Mapping__r.Boundary_Application__r.Name";
import FM_APP_CRITICALITY from "@salesforce/schema/Field_Mapping__c.Object_Mapping__r.Boundary_Application__r.Criticality__c";
import FM_APP_STATUS from "@salesforce/schema/Field_Mapping__c.Object_Mapping__r.Boundary_Application__r.Status__c";
import FM_APP_TYPE from "@salesforce/schema/Field_Mapping__c.Object_Mapping__r.Boundary_Application__r.Application_Type__c";
import FM_APP_TECH_OWNER from "@salesforce/schema/Field_Mapping__c.Object_Mapping__r.Boundary_Application__r.Technical_Owner__r.Name";
import FM_APP_BUSINESS_OWNER from "@salesforce/schema/Field_Mapping__c.Object_Mapping__r.Boundary_Application__r.Business_Owner__r.Name";

const APPLICATION_FIELDS = {
  Object_Mapping__c: {
    id: OM_APP_ID,
    name: OM_APP_NAME,
    criticality: OM_APP_CRITICALITY,
    status: OM_APP_STATUS,
    type: OM_APP_TYPE,
    technicalOwner: OM_APP_TECH_OWNER,
    businessOwner: OM_APP_BUSINESS_OWNER
  },
  Field_Mapping__c: {
    id: FM_APP_ID,
    name: FM_APP_NAME,
    criticality: FM_APP_CRITICALITY,
    status: FM_APP_STATUS,
    type: FM_APP_TYPE,
    technicalOwner: FM_APP_TECH_OWNER,
    businessOwner: FM_APP_BUSINESS_OWNER
  }
};

const OBJECT_MAPPING_FIELDS = {
  id: FM_OM_ID,
  name: FM_OM_NAME,
  objectApiName: FM_OM_OBJECT,
  operation: FM_OM_OPERATION,
  syncFrequency: FM_OM_SYNC
};

const CRITICALITY_BADGE_CLASS = {
  High: "slds-badge slds-theme_error",
  Medium: "slds-badge slds-theme_warning",
  Low: "slds-badge slds-theme_success"
};

/**
 * Shows the parent chain for an Object Mapping (its Boundary Application) or a Field Mapping
 * (its Object Mapping and Boundary Application) on the record page. Reads through Lightning
 * Data Service with optionalFields, so the user's field-level security and sharing apply and a
 * field the user cannot read is simply left blank instead of failing the whole component.
 */
export default class BoundaryParentChain extends LightningElement {
  @api recordId;
  @api objectApiName;

  record;
  errorMessage;

  get applicationFields() {
    return APPLICATION_FIELDS[this.objectApiName];
  }

  get isFieldMapping() {
    return this.objectApiName === "Field_Mapping__c";
  }

  get isSupported() {
    return Boolean(this.applicationFields);
  }

  get optionalFields() {
    if (!this.isSupported) {
      return undefined;
    }
    const fields = Object.values(this.applicationFields);
    return this.isFieldMapping
      ? [...fields, ...Object.values(OBJECT_MAPPING_FIELDS)]
      : fields;
  }

  @wire(getRecord, { recordId: "$recordId", optionalFields: "$optionalFields" })
  wiredRecord({ data, error }) {
    if (data) {
      this.record = data;
      this.errorMessage = undefined;
    } else if (error) {
      this.record = undefined;
      this.errorMessage =
        error?.body?.message || "The parent records could not be loaded.";
    }
  }

  get isLoading() {
    return this.isSupported && !this.record && !this.errorMessage;
  }

  get application() {
    if (!this.record) {
      return undefined;
    }
    const fields = this.applicationFields;
    const id = getFieldValue(this.record, fields.id);
    if (!id) {
      return undefined;
    }
    const criticality = getFieldValue(this.record, fields.criticality);
    return {
      id,
      url: `/lightning/r/Boundary_Application__c/${id}/view`,
      name: getFieldValue(this.record, fields.name),
      criticality:
        getFieldDisplayValue(this.record, fields.criticality) ||
        criticality ||
        "Not set",
      criticalityClass: CRITICALITY_BADGE_CLASS[criticality] || "slds-badge",
      status:
        getFieldDisplayValue(this.record, fields.status) ||
        getFieldValue(this.record, fields.status) ||
        "Not set",
      type:
        getFieldDisplayValue(this.record, fields.type) ||
        getFieldValue(this.record, fields.type) ||
        "Not set",
      technicalOwner:
        getFieldValue(this.record, fields.technicalOwner) || "Not set",
      businessOwner:
        getFieldValue(this.record, fields.businessOwner) || "Not set"
    };
  }

  get objectMapping() {
    if (!this.record || !this.isFieldMapping) {
      return undefined;
    }
    const id = getFieldValue(this.record, OBJECT_MAPPING_FIELDS.id);
    if (!id) {
      return undefined;
    }
    const operation = getFieldValue(
      this.record,
      OBJECT_MAPPING_FIELDS.operation
    );
    return {
      id,
      url: `/lightning/r/Object_Mapping__c/${id}/view`,
      name: getFieldValue(this.record, OBJECT_MAPPING_FIELDS.name),
      objectApiName:
        getFieldValue(this.record, OBJECT_MAPPING_FIELDS.objectApiName) ||
        "Not set",
      operation: operation ? operation.split(";").join(", ") : "Not set",
      syncFrequency:
        getFieldValue(this.record, OBJECT_MAPPING_FIELDS.syncFrequency) ||
        "Not documented"
    };
  }

  get showNoAccess() {
    return Boolean(this.record) && !this.application;
  }
}
